defmodule PremiereEcouteWeb.Mcp.Components.Discography.Search.Artist do
  @moduledoc "Search for artists by name"

  use Hermes.Server.Component, type: :tool, annotations: %{"readOnlyHint" => true}

  alias Hermes.Server.Response
  alias PremiereEcoute.Discography.Artist

  @max_results 50

  schema do
    field :name, :string, required: true, description: "Artist name to look for."
  end

  @impl true
  def execute(%{name: name}, frame) do
    artists =
      name
      |> Artist.search()
      |> Enum.take(@max_results)
      |> Enum.map(fn artist -> Map.take(artist, [:id, :name, :slug]) end)

    {:reply, Response.json(Response.tool(), %{artists: artists}), frame}
  end
end
