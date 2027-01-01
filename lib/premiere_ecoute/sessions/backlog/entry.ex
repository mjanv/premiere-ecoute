defmodule PremiereEcoute.Sessions.Backlog.Entry do
  @moduledoc """
  Entry of the backlog of a streamer: an album to listen to, added by the streamer or submitted by a viewer.

  The album may not be on Spotify yet: the entry then has no `album_id`, and may have no title when only the artist is known. What is known of
  its release is read from the `release` text, see `PremiereEcoute.Sessions.Backlog.Release`. `planned_on` is the day it is planned to be
  listened to, and `position` its place among the entries of this day. `session_id` is the session it was listened to in.
  `searched_at` is set when its album was looked for on Spotify on its day and not found for sure.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Sessions.Backlog.Release
  alias PremiereEcoute.Sessions.ListeningSession

  @type t :: %__MODULE__{
          id: integer() | nil,
          album_id: String.t() | nil,
          name: String.t() | nil,
          artist: String.t() | nil,
          artist_id: String.t() | nil,
          cover_url: String.t() | nil,
          source: :streamer | :viewer,
          submitter: String.t() | nil,
          release_date: Date.t() | nil,
          release_precision: Release.precision(),
          release_estimated: boolean(),
          planned_on: Date.t() | nil,
          position: integer(),
          searched_at: DateTime.t() | nil,
          user_id: integer() | nil,
          user: User.t() | Ecto.Association.NotLoaded.t(),
          session_id: integer() | nil,
          session: ListeningSession.t() | nil | Ecto.Association.NotLoaded.t(),
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  schema "album_picks" do
    field :album_id, :string
    field :name, :string
    field :artist, :string
    field :artist_id, :string
    field :cover_url, :string
    field :source, Ecto.Enum, values: [:streamer, :viewer], default: :streamer
    field :submitter, :string
    field :release, :string, virtual: true
    field :release_date, :date
    field :release_precision, Ecto.Enum, values: Release.precisions(), default: :unknown
    field :release_estimated, :boolean, default: false
    field :planned_on, :date
    field :position, :integer, default: 0
    field :searched_at, :utc_datetime

    belongs_to :user, User
    belongs_to :session, ListeningSession

    timestamps(type: :utc_datetime)
  end

  @doc "Entry changeset."
  @spec changeset(Ecto.Schema.t(), map()) :: Ecto.Changeset.t()
  def changeset(entry, attrs) do
    entry
    |> cast(attrs, [
      :album_id,
      :name,
      :artist,
      :artist_id,
      :cover_url,
      :source,
      :submitter,
      :user_id,
      :session_id,
      :release_estimated
    ])
    |> put_release(attrs)
    |> forget_search()
    |> validate_required([:artist, :user_id, :source])
    |> validate_name()
    |> validate_length(:name, min: 1, max: 500)
    |> validate_length(:artist, min: 1, max: 255)
    |> validate_length(:cover_url, max: 1000)
    |> validate_inclusion(:source, [:streamer, :viewer])
    |> unique_constraint([:user_id, :album_id])
    |> unique_constraint([:user_id, :name], name: :album_picks_waiting_index)
    |> foreign_key_constraint(:user_id)
  end

  # What was not found may be, once more is known of it
  defp forget_search(changeset) do
    if Enum.any?([:album_id, :name, :artist, :release_date], &changed?(changeset, &1)),
      do: put_change(changeset, :searched_at, nil),
      else: changeset
  end

  # An album on Spotify has a title
  defp validate_name(changeset) do
    if get_field(changeset, :album_id), do: validate_required(changeset, [:name]), else: changeset
  end

  # An empty release is a change, to an unknown one, which `cast/3` would not see
  defp put_release(changeset, %{release: text}), do: put_release_text(changeset, text)
  defp put_release(changeset, %{"release" => text}), do: put_release_text(changeset, text)

  # That of an album of Spotify
  defp put_release(changeset, %{release_date: %Date{} = date}),
    do:
      changeset
      |> put_change(:release_date, date)
      |> put_change(:release_precision, :day)
      |> put_change(:release_estimated, false)

  defp put_release(changeset, _attrs), do: put_estimated(changeset)

  defp put_release_text(changeset, text) do
    case Release.parse(text) do
      {:ok, {date, precision}} ->
        changeset |> put_change(:release_date, date) |> put_change(:release_precision, precision) |> put_estimated()

      {:error, :invalid_release} ->
        add_error(changeset, :release, "must be like 2027-05-14, 2027-05, 2027-Q2 or 2027")
    end
  end

  # A period is vague enough
  defp put_estimated(changeset) do
    if get_field(changeset, :release_precision) == :day, do: changeset, else: put_change(changeset, :release_estimated, false)
  end

  @doc "What is known of the release of an entry."
  @spec release(t()) :: Release.t()
  def release(%__MODULE__{release_date: date, release_precision: precision}), do: {date, precision}
end
