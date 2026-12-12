defmodule PremiereEcoute.Agenda.Sale.Artist do
  @moduledoc """
  An artist billed on a sale. List order is billing order, headliner first.

  `artist_id` links to `Discography.Artist` when the artist was picked from the discography, `nil` for free text.
  """

  use Ecto.Schema

  import Ecto.Changeset

  @type t :: %__MODULE__{name: String.t() | nil, artist_id: integer() | nil}

  @derive Jason.Encoder
  @primary_key false
  embedded_schema do
    field :name, :string
    field :artist_id, :integer
  end

  @doc "Artist changeset."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(artist, attrs) do
    artist
    |> cast(attrs, [:name, :artist_id])
    |> validate_required([:name])
  end
end
