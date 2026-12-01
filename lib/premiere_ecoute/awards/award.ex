defmodule PremiereEcoute.Awards.Award do
  @moduledoc """
  Album of the year vote of a streamer.

  One per streamer and year. The streamer curates the nominees while the award is a `:draft`, viewers rank their top `top_n` while it is `:open`, and the results are public once it is `:closed`. Ballots are also refused after `closes_at`, which defaults to the Wrapped reveal (December 14th) so the community top is ready for it.
  """

  use PremiereEcouteCore.Aggregate,
    root: [:streamer, :nominees],
    identity: [:user_id, :year],
    json: [:id, :year, :title, :status, :top_n, :closes_at, :nominees]

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Awards.Nominee

  @statuses [:draft, :open, :closed]

  @type status :: :draft | :open | :closed

  @type t :: %__MODULE__{
          id: integer() | nil,
          year: integer() | nil,
          title: String.t() | nil,
          status: status(),
          top_n: integer(),
          closes_at: DateTime.t() | nil,
          user_id: integer() | nil,
          streamer: entity(User.t()),
          nominees: entity([Nominee.t()]),
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  schema "awards" do
    field :year, :integer
    field :title, :string
    field :status, Ecto.Enum, values: @statuses, default: :draft
    field :top_n, :integer, default: 5
    field :closes_at, :utc_datetime

    belongs_to :streamer, User, foreign_key: :user_id
    has_many :nominees, Nominee, preload_order: [desc_nulls_last: :viewer_score, asc: :name]

    timestamps(type: :utc_datetime)
  end

  @doc "Award changeset."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(award, attrs) do
    award
    |> cast(attrs, [:year, :title, :status, :top_n, :closes_at, :user_id])
    |> validate_required([:year, :title, :status, :top_n, :user_id])
    |> validate_length(:title, min: 1, max: 255)
    |> validate_number(:top_n, greater_than_or_equal_to: 1, less_than_or_equal_to: 10)
    |> unique_constraint([:user_id, :year])
    |> foreign_key_constraint(:user_id)
  end

  @doc "Default closing date of a year's vote: the start of the Wrapped campaign (see `PremiereEcoute.Wrapped.Recap.campaign_year/1`)."
  @spec default_closes_at(integer()) :: DateTime.t()
  def default_closes_at(year), do: DateTime.new!(Date.new!(year, 12, 14), ~T[00:00:00], "Etc/UTC")

  @doc "Returns the award of a streamer for a year, nil if none."
  @spec for_streamer(User.t(), integer()) :: t() | nil
  def for_streamer(%User{id: user_id}, year), do: get_by(user_id: user_id, year: year)

  @doc "Creates the draft award of a streamer for a year, or returns the existing one."
  @spec open_draft(User.t(), integer()) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def open_draft(%User{id: user_id} = streamer, year) do
    case for_streamer(streamer, year) do
      nil -> create(%__MODULE__{user_id: user_id, year: year, title: "Album #{year}", closes_at: default_closes_at(year)})
      award -> {:ok, award}
    end
  end

  @doc "Whether viewers can submit a ballot now."
  @spec accepting_ballots?(t(), DateTime.t()) :: boolean()
  def accepting_ballots?(award, now \\ DateTime.utc_now())
  def accepting_ballots?(%__MODULE__{status: :open, closes_at: nil}, _now), do: true
  def accepting_ballots?(%__MODULE__{status: :open, closes_at: closes_at}, now), do: DateTime.before?(now, closes_at)
  def accepting_ballots?(_award, _now), do: false

  @doc "Whether the results can be shown to viewers."
  @spec revealed?(t(), DateTime.t()) :: boolean()
  def revealed?(award, now \\ DateTime.utc_now())
  def revealed?(%__MODULE__{status: :closed}, _now), do: true
  def revealed?(%__MODULE__{status: :open, closes_at: %DateTime{} = closes_at}, now), do: not DateTime.before?(now, closes_at)
  def revealed?(_award, _now), do: false

  @doc "Opens a draft award to ballots. Refused without at least `top_n` nominees."
  @spec open(t()) :: {:ok, t()} | {:error, :not_enough_nominees | :invalid_status | Ecto.Changeset.t()}
  def open(%__MODULE__{status: :draft, nominees: nominees, top_n: top_n} = award) do
    if length(nominees) >= top_n, do: __MODULE__.update(award, %{status: :open}), else: {:error, :not_enough_nominees}
  end

  def open(_award), do: {:error, :invalid_status}

  @doc "Closes an open award, freezing ballots and revealing the results."
  @spec close(t()) :: {:ok, t()} | {:error, :invalid_status | Ecto.Changeset.t()}
  def close(%__MODULE__{status: :open} = award), do: __MODULE__.update(award, %{status: :closed})
  def close(_award), do: {:error, :invalid_status}
end
