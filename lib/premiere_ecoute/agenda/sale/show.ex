defmodule PremiereEcoute.Agenda.Sale.Show do
  @moduledoc """
  A show covered by a sale. `date` and `time` are local wall-clock values at the venue.
  """

  use Ecto.Schema

  import Ecto.Changeset

  @type t :: %__MODULE__{
          date: Date.t() | nil,
          time: Time.t() | nil,
          venue: String.t() | nil,
          city: String.t() | nil,
          country: String.t() | nil
        }

  @derive Jason.Encoder
  @primary_key false
  embedded_schema do
    field :date, :date
    field :time, :time
    field :venue, :string
    field :city, :string
    field :country, :string
  end

  @doc "Show changeset."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(show, attrs) do
    show
    |> cast(attrs, [:date, :time, :venue, :city, :country])
    |> validate_required([:date])
    |> update_change(:city, &(&1 |> String.trim() |> String.downcase()))
  end
end
