defmodule PremiereEcoute.Sessions.ListeningSession.Review do
  @moduledoc false

  use PremiereEcouteCore.Aggregate, root: [:user, :likes], json: [:id]

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.ListeningSession.ReviewLike

  @type t :: %__MODULE__{}

  schema "reviews" do
    field :role, Ecto.Enum, values: [:streamer, :viewer]

    field :watched_on, :date, default: nil
    field :watched_before, :boolean, default: false

    field :content, :string, default: ""

    field :tags, {:array, :string}, default: []
    field :rating, :float, default: 0.0
    field :like, :boolean

    belongs_to :session, ListeningSession
    belongs_to :album, Album
    belongs_to :user, User

    has_many :likes, ReviewLike

    field :likes_count, :integer, virtual: true, default: 0
    # Virtual: round-trips the raw tag input string through the form without losing it on re-render.
    field :tags_input, :string, virtual: true, default: ""

    timestamps(type: :utc_datetime)
  end

  @doc "Fetches paginated reviews for admin, optionally filtered by username or album name."
  @spec list_for_admin(String.t(), pos_integer(), pos_integer()) :: Scrivener.Page.t()
  def list_for_admin(search \\ "", page_number, page_size) do
    __MODULE__
    |> then(fn q ->
      if search != "" do
        term = "%#{search}%"

        q
        |> join(:left, [r], u in assoc(r, :user), as: :user)
        |> join(:left, [r], a in assoc(r, :album), as: :album)
        |> where([r, user: u, album: a], ilike(u.username, ^term) or ilike(a.name, ^term))
      else
        q
      end
    end)
    |> order_by(desc: :inserted_at)
    |> preload([:user, :album, :likes])
    |> Repo.paginate(page: page_number, page_size: page_size)
  end

  @doc """
  User-facing changeset. Casts only content fields, so it is safe to feed with client params.

  `role`, `user_id`, `session_id` and `album_id` are ignored; set them with `internal_changeset/2`.
  """
  @spec changeset(Ecto.Schema.t(), map()) :: Ecto.Changeset.t()
  def changeset(review, attrs) do
    review
    |> cast(attrs, [:watched_on, :watched_before, :content, :tags, :tags_input, :rating, :like])
    |> validate_length(:content, max: 5000)
    |> validate_number(:rating, greater_than_or_equal_to: 0.0, less_than_or_equal_to: 5.0)
  end

  @doc """
  Internal changeset for server-trusted fields (`role`, `user_id`, `session_id`, `album_id`).

  Values are applied with `put_change` and must never come from client params. Only keys present
  in `attrs` are changed. Also runs the ownership validations and constraints.
  """
  @spec internal_changeset(Ecto.Schema.t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def internal_changeset(review_or_changeset, attrs) do
    attrs
    |> Map.take([:role, :user_id, :session_id, :album_id])
    |> Enum.reduce(change(review_or_changeset), fn {key, value}, changeset -> put_change(changeset, key, value) end)
    |> validate_required([:user_id])
    |> validate_inclusion(:role, [:streamer, :viewer])
    |> validate_at_least_one_target()
    |> unique_constraint([:session_id, :user_id], name: :reviews_session_id_user_id_index)
    |> unique_constraint([:album_id, :user_id], name: :reviews_album_id_user_id_index)
    |> foreign_key_constraint(:session_id)
    |> foreign_key_constraint(:album_id)
    |> foreign_key_constraint(:user_id)
  end

  # Mirrors DB check constraint — at least one of session_id/album_id must be set.
  defp validate_at_least_one_target(changeset) do
    session_id = get_field(changeset, :session_id)
    album_id = get_field(changeset, :album_id)

    if is_nil(session_id) and is_nil(album_id) do
      add_error(changeset, :base, "must be linked to a session or an album")
    else
      changeset
    end
  end
end
