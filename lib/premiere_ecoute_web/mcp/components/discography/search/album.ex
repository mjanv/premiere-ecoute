defmodule PremiereEcouteWeb.Mcp.Components.Discography.Search.Album do
  @moduledoc "Search for albums by album/artist name, or list all albums for a given artist_id"

  use Hermes.Server.Component, type: :tool, annotations: %{"readOnlyHint" => true}

  alias Hermes.Server.Response
  alias PremiereEcoute.Discography.Album

  @max_results 50

  schema do
    field :name, :string, description: "Album or artist name to look for. Required without artist_id."
    field :artist_id, :integer, description: "Artist id, as returned by search_artists. Takes precedence over name."
  end

  @impl true
  def execute(%{artist_id: artist_id}, frame) when not is_nil(artist_id) do
    albums =
      artist_id
      |> Album.list_for_artist()
      |> Enum.map(&format/1)

    {:reply, Response.json(Response.tool(), %{albums: albums}), frame}
  end

  def execute(%{name: name}, frame) when not is_nil(name) do
    albums =
      Album.search(name)
      |> Enum.take(@max_results)
      |> Enum.map(&format/1)

    {:reply, Response.json(Response.tool(), %{albums: albums}), frame}
  end

  def execute(_params, frame) do
    {:reply, Response.error(Response.tool(), "Provide either `name` or `artist_id`."), frame}
  end

  defp format(album), do: Map.take(album, [:id, :name, :release_date, :total_tracks, :artist])
end
