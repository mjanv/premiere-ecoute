defmodule PremiereEcoute.Discography.AlbumArtist do
  @moduledoc false

  use Ecto.Schema

  import Ecto.Query, only: [dynamic: 2]

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Artist

  @type t :: %__MODULE__{album_id: integer() | nil, artist_id: integer() | nil, position: integer() | nil}

  @primary_key false
  schema "album_artists" do
    belongs_to :album, Album
    belongs_to :artist, Artist
    # Given by the database, in the order the artists are credited
    field :position, :integer
  end

  @doc "Order of the artists of a record: as credited, the main one first."
  @spec preload_order() :: keyword()
  def preload_order, do: [asc: dynamic([_artist, credit], credit.position)]
end
