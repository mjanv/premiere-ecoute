defmodule PremiereEcoute.Agenda.Bookmark do
  @moduledoc """
  A user's private bookmark on a sale. It follows the sale, so it covers every phase and show, including later ones.
  """

  use PremiereEcouteCore.Aggregate, identity: [:user_id, :sale_id]

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Agenda.Sale

  @type t :: %__MODULE__{
          id: integer() | nil,
          user_id: integer() | nil,
          user: entity(User.t()),
          sale_id: integer() | nil,
          sale: entity(Sale.t()),
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  schema "bookmarks" do
    belongs_to :user, User
    belongs_to :sale, Sale

    timestamps(type: :utc_datetime)
  end

  @doc "Bookmark changeset."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(bookmark, attrs) do
    bookmark
    |> cast(attrs, [:user_id, :sale_id])
    |> validate_required([:user_id, :sale_id])
    |> unique_constraint([:user_id, :sale_id])
    |> foreign_key_constraint(:sale_id)
  end

  @doc "Removes the user's bookmark on a sale, if any."
  @spec remove(integer(), integer()) :: {:ok, non_neg_integer()}
  def remove(user_id, sale_id) do
    {count, _} = Repo.delete_all(from b in __MODULE__, where: b.user_id == ^user_id and b.sale_id == ^sale_id)
    {:ok, count}
  end

  @doc "Sales bookmarked by a user, deleted ones left out."
  @spec sales(integer()) :: [Sale.t()]
  def sales(user_id) do
    Repo.all(
      from s in Sale,
        join: b in __MODULE__,
        on: b.sale_id == s.id and b.user_id == ^user_id,
        where: is_nil(s.deleted_at)
    )
  end

  @doc "Ids of the sales a user bookmarked."
  @spec sale_ids(integer()) :: MapSet.t(integer())
  def sale_ids(user_id) do
    MapSet.new(Repo.all(from b in __MODULE__, where: b.user_id == ^user_id, select: b.sale_id))
  end
end
