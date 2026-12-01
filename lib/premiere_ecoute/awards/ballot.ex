defmodule PremiereEcoute.Awards.Ballot do
  @moduledoc """
  Ranked top of a viewer for an award.

  `picks` holds nominee ids, best first. A viewer has one ballot per award and can replace it until the award stops accepting ballots.
  """

  use PremiereEcouteCore.Aggregate,
    identity: [:award_id, :user_id],
    json: [:id, :award_id, :picks]

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Awards.Award

  @type t :: %__MODULE__{
          id: integer() | nil,
          picks: [integer()],
          award_id: integer() | nil,
          user_id: integer() | nil,
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  schema "award_ballots" do
    field :picks, {:array, :integer}, default: []

    belongs_to :award, Award
    belongs_to :user, User

    timestamps(type: :utc_datetime)
  end

  @doc "Ballot changeset."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(ballot, attrs) do
    ballot
    |> cast(attrs, [:picks, :award_id, :user_id])
    |> validate_required([:picks, :award_id, :user_id])
    |> validate_length(:picks, min: 1)
    |> unique_constraint([:award_id, :user_id])
    |> foreign_key_constraint(:award_id)
  end

  @doc "Returns the ballot of a viewer for an award, nil if none."
  @spec for_viewer(Award.t(), User.t()) :: t() | nil
  def for_viewer(%Award{id: award_id}, %User{id: user_id}), do: get_by(award_id: award_id, user_id: user_id)

  @doc "Returns the picks of every ballot of an award."
  @spec picks(Award.t()) :: [[integer()]]
  def picks(%Award{id: award_id}), do: Repo.all(from(b in __MODULE__, where: b.award_id == ^award_id, select: b.picks))

  @doc "Counts the ballots of an award."
  @spec total(Award.t()) :: non_neg_integer()
  def total(%Award{id: award_id}), do: Repo.aggregate(from(b in __MODULE__, where: b.award_id == ^award_id), :count)
end
