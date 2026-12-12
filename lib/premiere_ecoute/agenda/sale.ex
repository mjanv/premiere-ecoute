defmodule PremiereEcoute.Agenda.Sale do
  @moduledoc """
  An on-sale campaign for a set of shows: its artists, its shows and its phases in order.

  Only the creator (`user_id`) writes a sale. History lives in the `sale-<id>` event stream.
  """

  use PremiereEcouteCore.Aggregate,
    json: [:id, :user_id, :timezone, :deleted_at, :artists, :shows, :phases]

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Agenda.Sale.Artist
  alias PremiereEcoute.Agenda.Sale.Phase
  alias PremiereEcoute.Agenda.Sale.Show

  @type t :: %__MODULE__{
          id: integer() | nil,
          user_id: integer() | nil,
          user: entity(User.t()),
          timezone: String.t() | nil,
          deleted_at: DateTime.t() | nil,
          artists: [Artist.t()],
          shows: [Show.t()],
          phases: [Phase.t()],
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  schema "sales" do
    belongs_to :user, User
    field :timezone, :string
    field :deleted_at, :utc_datetime

    embeds_many :artists, Artist, on_replace: :delete
    embeds_many :shows, Show, on_replace: :delete
    embeds_many :phases, Phase, on_replace: :delete

    timestamps(type: :utc_datetime)
  end

  @doc """
  Sale changeset. The creator is set on the struct, never from params. Phase wall-clock times are read in the
  sale's `timezone`.
  """
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(sale, attrs) do
    changeset =
      sale
      |> cast(attrs, [:timezone])
      |> validate_required([:timezone])
      |> validate_change(:timezone, fn :timezone, zone ->
        if PremiereEcouteCore.Timezone.exists?(zone), do: [], else: [timezone: "is not a known time zone"]
      end)

    timezone = if changeset.errors[:timezone], do: nil, else: get_field(changeset, :timezone)

    changeset
    |> cast_embed(:artists, required: true, required_message: "add at least one artist")
    |> cast_embed(:shows)
    |> cast_embed(:phases,
      with: &Phase.changeset(&1, &2, timezone),
      required: true,
      required_message: "add at least one phase"
    )
  end

  @doc "Fetches a sale that is not deleted."
  @spec get_visible(integer()) :: t() | nil
  def get_visible(id), do: Repo.one(from s in __MODULE__, where: s.id == ^id and is_nil(s.deleted_at))

  @doc "Sales that are not deleted."
  @spec list_visible() :: [t()]
  def list_visible, do: Repo.all(from s in __MODULE__, where: is_nil(s.deleted_at))
end
