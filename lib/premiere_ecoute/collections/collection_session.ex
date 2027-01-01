defmodule PremiereEcoute.Collections.CollectionSession do
  @moduledoc """
  Collection session aggregate.

  Manages a live curation session where tracks from an origin playlist are played and decided
  upon (kept, rejected, or skipped). Decided tracks are synced to the destination playlist
  upon completion.

  Decisions are stored as three arrays of track_ids directly on the session.

  The streamer can give a collection a name, otherwise it goes by its origin playlist.
  """

  use PremiereEcouteCore.Aggregate,
    root: [
      user: [:twitch, :spotify],
      origin_playlist: [],
      destination_playlist: []
    ],
    json: [:id, :name, :status, :current_index, :kept, :rejected, :skipped]

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Discography.LibraryPlaylist
  alias PremiereEcoute.Events.CollectionCreated
  alias PremiereEcoute.Events.CollectionDeleted
  alias PremiereEcoute.Events.Store

  @type t :: %__MODULE__{
          id: integer() | nil,
          name: String.t() | nil,
          status: :pending | :active | :completed,
          current_index: integer(),
          kept: [String.t()],
          rejected: [String.t()],
          skipped: [String.t()],
          options: map(),
          user: entity(User.t()),
          origin_playlist: entity(LibraryPlaylist.t()),
          destination_playlist: entity(LibraryPlaylist.t()),
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  schema "collection_sessions" do
    field :name, :string
    field :status, Ecto.Enum, values: [:pending, :active, :completed], default: :pending
    field :current_index, :integer, default: 0

    field :kept, {:array, :string}, default: []
    field :rejected, {:array, :string}, default: []
    field :skipped, {:array, :string}, default: []
    field :options, :map, default: %{}

    belongs_to :user, User
    belongs_to :origin_playlist, LibraryPlaylist
    belongs_to :destination_playlist, LibraryPlaylist

    timestamps(type: :utc_datetime)
  end

  @doc "Creates changeset for collection session."
  @spec changeset(Ecto.Schema.t(), map()) :: Ecto.Changeset.t()
  def changeset(session, attrs) do
    session
    |> cast(attrs, [
      :name,
      :status,
      :current_index,
      :kept,
      :rejected,
      :skipped,
      :options,
      :user_id,
      :origin_playlist_id,
      :destination_playlist_id
    ])
    |> update_change(:name, &(&1 && String.trim(&1)))
    |> validate_length(:name, max: 100)
    |> validate_required([:user_id, :origin_playlist_id, :destination_playlist_id])
    |> validate_inclusion(:status, [:pending, :active, :completed])
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:origin_playlist_id)
    |> foreign_key_constraint(:destination_playlist_id)
  end

  @doc "Returns the name of a collection, or the title of its origin playlist when it has none."
  @spec title(t()) :: String.t()
  def title(%__MODULE__{name: nil, origin_playlist: %LibraryPlaylist{title: title}}), do: title
  def title(%__MODULE__{name: name}), do: name

  @doc "Creates a collection session and publishes CollectionCreated event."
  @spec create(map()) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def create(attrs) do
    attrs
    |> super()
    |> Store.ok("collection", fn session -> %CollectionCreated{id: session.id} end)
  end

  @doc "Transitions session from pending to active."
  @spec start(t()) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def start(%__MODULE__{} = session) do
    session
    |> changeset(%{status: :active})
    |> Repo.update()
  end

  @doc "Transitions session from active to completed."
  @spec complete(t()) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def complete(%__MODULE__{} = session) do
    session
    |> changeset(%{status: :completed})
    |> Repo.update()
  end

  @doc "Deletes a collection session and publishes CollectionDeleted event."
  @spec delete(t()) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def delete(%__MODULE__{} = session) do
    session
    |> Repo.delete()
    |> Store.ok("collection", fn s -> %CollectionDeleted{id: s.id} end)
  end

  @doc "Counts the sessions all the streamers (not the admins) created during a year and completed."
  @spec count_by_streamers(integer()) :: integer()
  def count_by_streamers(year) do
    from(s in __MODULE__,
      join: u in assoc(s, :user),
      where: u.role == :streamer and s.status == :completed,
      where: fragment("extract(year from ?)", s.inserted_at) == ^year
    )
    |> Repo.aggregate(:count)
  end

  @doc "Returns all sessions for a user, ordered by most recent."
  @spec all_for_user(User.t()) :: [t()]
  def all_for_user(%User{id: user_id}) do
    from(s in __MODULE__,
      where: s.user_id == ^user_id,
      order_by: [desc: s.inserted_at]
    )
    |> Repo.all()
    |> preload()
  end

  @doc """
  Returns the last collection a user started or prepared and did not finish, if any.
  """
  @spec current_for_user(User.t()) :: t() | nil
  def current_for_user(%User{id: user_id}) do
    from(s in __MODULE__,
      where: s.user_id == ^user_id and s.status in [:pending, :active],
      order_by: [asc: s.status, desc: s.updated_at],
      limit: 1
    )
    |> Repo.one()
    |> preload()
  end
end
