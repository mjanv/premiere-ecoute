defmodule PremiereEcoute.Wrapped.Draft do
  @moduledoc """
  Wrapped computed ahead for a viewer of the chat who has no account yet, known by their Twitch identifier only.

  It becomes a `PremiereEcoute.Wrapped.Recap` when they log in (`PremiereEcoute.Wrapped.Services.PrepareDrafts.claim/2`), and nobody can see it before that.
  """

  use PremiereEcouteCore.Aggregate,
    identity: [:viewer_id, :year]

  alias PremiereEcoute.Wrapped.Recap

  @type t :: %__MODULE__{
          id: integer() | nil,
          viewer_id: String.t() | nil,
          year: integer() | nil,
          cards: [map()],
          version: integer() | nil,
          computed_at: DateTime.t() | nil,
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  schema "wrapped_drafts" do
    field :viewer_id, :string
    field :year, :integer
    field :cards, {:array, :map}, default: []
    field :version, :integer
    field :computed_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @doc "Draft changeset."
  @spec changeset(Ecto.Schema.t(), map()) :: Ecto.Changeset.t()
  def changeset(draft, attrs) do
    draft
    |> cast(attrs, [:viewer_id, :year, :cards, :version, :computed_at])
    |> validate_required([:viewer_id, :year, :version, :computed_at])
    |> unique_constraint([:viewer_id, :year])
  end

  @doc "Inserts the draft of a viewer for a year, or replaces the one they have."
  @spec store(String.t(), integer(), map()) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def store(viewer_id, year, attrs) do
    %__MODULE__{}
    |> changeset(Map.merge(attrs, %{viewer_id: viewer_id, year: year}))
    |> Repo.insert(
      on_conflict: {:replace, [:cards, :version, :computed_at, :updated_at]},
      conflict_target: [:viewer_id, :year],
      returning: true
    )
  end

  @doc "Removes the draft of a viewer for a year and gives it, or `nil` without one. Two callers at once do not both get it."
  @spec take(String.t(), integer()) :: t() | nil
  def take(viewer_id, year) do
    {_count, drafts} = Repo.delete_all(from(d in __MODULE__, where: d.viewer_id == ^viewer_id and d.year == ^year, select: d))

    List.first(drafts)
  end

  @doc "When each draft of a year was computed, by viewer, those of an older set of cards left out."
  @spec computed(integer()) :: %{String.t() => DateTime.t()}
  def computed(year) do
    from(d in __MODULE__, where: d.year == ^year and d.version == ^Recap.version(), select: {d.viewer_id, d.computed_at})
    |> Repo.all()
    |> Map.new()
  end

  @doc "Counts the drafts of a year that have cards to show."
  @spec ready(integer()) :: integer()
  def ready(year) do
    from(d in __MODULE__, where: d.year == ^year and d.version == ^Recap.version() and fragment("cardinality(?) > 0", d.cards))
    |> Repo.aggregate(:count)
  end

  @doc "Deletes every draft."
  @spec clear() :: :ok
  def clear do
    Repo.delete_all(__MODULE__)
    :ok
  end
end
