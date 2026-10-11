defmodule PremiereEcoute.Sessions.Scores.Vote do
  @moduledoc """
  Individual vote aggregate.

  Stores viewer votes during listening sessions, parses vote values from chat messages against configured vote options, and enforces uniqueness per viewer-session-track combination. Votes of `:album` scope rate the whole album: they have no track and are unique per viewer-session combination.
  """

  use PremiereEcouteCore.Aggregate,
    json: [:value, :scope, :track_id, :session_id, :viewer_id, :inserted_at]

  alias PremiereEcoute.Repo
  alias PremiereEcoute.Sessions.ListeningSession

  @type t :: %__MODULE__{
          id: integer() | nil,
          viewer_id: String.t() | nil,
          track_id: String.t() | nil,
          scope: :track | :album,
          value: integer() | nil,
          is_streamer: boolean(),
          session: entity(ListeningSession.t()),
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  schema "votes" do
    field :viewer_id, :string
    field :track_id, :id
    field :scope, Ecto.Enum, values: [:track, :album], default: :track
    field :value, :string
    field :is_streamer, :boolean, default: false

    belongs_to :session, ListeningSession

    timestamps(type: :utc_datetime)
  end

  @doc """
  Creates changeset for vote validation.

  Validates required fields and enforces uniqueness per viewer-session-track combination, or per viewer-session combination for album votes.
  """
  @spec changeset(Ecto.Schema.t(), map()) :: Ecto.Changeset.t()
  def changeset(vote, attrs) do
    vote
    |> cast(attrs, [:viewer_id, :session_id, :track_id, :scope, :is_streamer, :value])
    |> validate_required([:viewer_id, :session_id, :scope, :is_streamer, :value])
    |> validate_scope()
    |> unique_constraint([:viewer_id, :session_id, :track_id], name: :vote_index)
    |> unique_constraint([:viewer_id, :session_id], name: :album_vote_index)
    |> check_constraint(:track_id, name: :vote_scope_track)
    |> foreign_key_constraint(:session_id)
  end

  defp validate_scope(changeset) do
    case get_field(changeset, :scope) do
      :album -> put_change(changeset, :track_id, nil)
      _ -> validate_required(changeset, [:track_id])
    end
  end

  @doc "Counts all votes cast by a viewer."
  @spec count_for_viewer(String.t()) :: integer()
  def count_for_viewer(viewer_id) do
    from(v in __MODULE__, where: v.viewer_id == ^viewer_id)
    |> Repo.aggregate(:count)
  end

  @doc """
  Parses vote value from chat message against vote options.

  Matches exact vote option or message ending with vote option pattern. Returns error if multiple vote options detected.
  """
  @spec from_message(String.t(), list(String.t())) :: {:ok, String.t()} | {:error, String.t()}
  def from_message(message, vote_options) do
    # Check if message is exactly a vote option
    if message in vote_options do
      {:ok, message}
    else
      # Check if message ends with " <vote>" pattern
      vote_options
      |> Enum.filter(fn option -> String.ends_with?(message, " #{option}") end)
      |> case do
        [vote] ->
          if Enum.any?(vote_options, fn option -> option != vote and contains_token?(message, option) end) do
            {:error, message}
          else
            {:ok, vote}
          end

        _ ->
          {:error, message}
      end
    end
  end

  defp contains_token?(message, option) do
    Regex.match?(~r/(?<![\w])#{Regex.escape(option)}(?![\w])/u, message)
  end

  @doc """
  Returns the vote summary of a viewer on a session, or `nil` without votes.

  Numeric sessions return the average formatted as `avg/max`. Text sessions (e.g. smash/pass) return the viewer's most frequent choice, the first alphabetically on ties.
  """
  @spec get_vote_message(integer(), term(), [String.t()]) :: String.t() | nil
  def get_vote_message(session_id, viewer_id, vote_options) do
    if Enum.all?(vote_options || [], &match?({_, ""}, Integer.parse(&1))) do
      numeric_vote_message(session_id, viewer_id, vote_options)
    else
      text_vote_message(session_id, viewer_id)
    end
  end

  defp text_vote_message(session_id, viewer_id) do
    from(v in __MODULE__,
      where: v.session_id == ^session_id and v.viewer_id == ^viewer_id,
      group_by: v.value,
      order_by: [desc: count(v.id), asc: v.value],
      limit: 1,
      select: v.value
    )
    |> Repo.one()
  end

  defp numeric_vote_message(session_id, viewer_id, vote_options) do
    from(v in __MODULE__,
      where: v.session_id == ^session_id and v.viewer_id == ^viewer_id,
      select: avg(fragment("CAST(? AS FLOAT)", v.value))
    )
    |> Repo.one()
    |> case do
      nil -> nil
      avg -> "#{Float.round(avg, 1)}/#{List.last(vote_options)}"
    end
  end

  @doc """
  Fetches all votes cast by a viewer for a list of track ids.

  Returns a list of maps with track_id, score, and inserted_at, ordered by track_id then most recent first.
  """
  @spec for_tracks_and_viewer(list(integer()), String.t()) :: list(map())
  def for_tracks_and_viewer(track_ids, viewer_id) do
    from(v in __MODULE__,
      where: v.track_id in ^track_ids and v.viewer_id == ^viewer_id,
      select: %{track_id: v.track_id, score: v.value, inserted_at: v.inserted_at},
      order_by: [v.track_id, desc: v.inserted_at]
    )
    |> Repo.all()
  end

  @doc """
  Returns the average vote of a viewer in each of the sessions, by session id. The votes in words (smash, pass) are left out.
  """
  @spec viewer_averages(String.t(), [integer()]) :: %{integer() => float()}
  def viewer_averages(viewer_id, session_ids) do
    from(v in __MODULE__,
      where: v.viewer_id == ^viewer_id and v.session_id in ^session_ids,
      where: fragment("? ~ '^[0-9]+$'", v.value),
      group_by: v.session_id,
      select: {v.session_id, fragment("AVG((?)::integer)::float", v.value)}
    )
    |> Repo.all()
    |> Map.new()
  end
end
