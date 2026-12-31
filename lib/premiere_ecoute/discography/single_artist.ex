defmodule PremiereEcoute.Discography.SingleArtist do
  @moduledoc false

  use Ecto.Schema

  import Ecto.Query, only: [dynamic: 2]

  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Discography.Single

  @type t :: %__MODULE__{single_id: integer() | nil, artist_id: integer() | nil, position: integer() | nil}

  @primary_key false
  schema "single_artists" do
    belongs_to :single, Single
    belongs_to :artist, Artist
    # Given by the database, in the order the artists are credited
    field :position, :integer
  end

  @doc "Order of the artists of a record: as credited, the main one first."
  @spec preload_order() :: keyword()
  def preload_order, do: [asc: dynamic([_artist, credit], credit.position)]
end
