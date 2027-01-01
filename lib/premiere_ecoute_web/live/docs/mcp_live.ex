defmodule PremiereEcouteWeb.Docs.McpLive do
  @moduledoc """
  Public reference of the MCP server, laid out like the render of an OpenAPI specification: a menu, then for each operation what it takes and an
  example call beside it. It stands apart from the pages of the app.

  It is read from the components registered on `PremiereEcouteWeb.Mcp.Server`, so it shows what clients see. Their names and descriptions are the
  metadata of the protocol, written for the models. As a developer reference, the whole page is in English only.
  """

  use PremiereEcouteWeb, :live_view

  alias PremiereEcouteWeb.Mcp.Server

  @domains ~w(Discography Wantlist Radio Sessions Backlog)

  # Values of the example calls, by name of field
  @examples %{
    "album_id" => 42,
    "artist" => "Daft Punk",
    "artist_id" => 7,
    "artist_name" => "Daft Punk",
    "broadcaster_twitch_id" => "123456789",
    "item_id" => 12,
    "limit" => 10,
    "name" => "Discovery",
    "planned_from" => "2027-05-01",
    "planned_on" => "2027-05-14",
    "planned_to" => "2027-05-31",
    "record_id" => 42,
    "release" => "2027-Q2",
    "release_estimated" => false,
    "session_id" => 128,
    "spotify_album" => "https://open.spotify.com/album/2noRn2Aes5aoNVsU6iWThc",
    "state" => "ready",
    "title" => "Discovery",
    "type" => "album",
    "username" => "some_streamer"
  }

  @impl true
  def mount(_params, _session, socket) do
    url = PremiereEcouteWeb.Endpoint.url() <> "/mcp"
    tools = Enum.group_by(Server.__components__(:tool), &domain/1)

    socket
    |> assign(page_title: "MCP reference", url: url)
    |> assign(:snippets, snippets(url))
    |> assign(:groups, for(domain <- @domains, tools[domain], do: {domain, tools[domain]}))
    |> assign(:resources, Server.__components__(:resource))
    |> assign(:prompts, Server.__components__(:prompt))
    |> then(fn socket -> {:ok, socket} end)
  end

  defp domain(%{handler: handler}) do
    handler |> Module.split() |> Enum.drop_while(&(&1 != "Components")) |> Enum.at(1)
  end

  defp access(%{annotations: %{"readOnlyHint" => true}}), do: {"read", "Reads"}
  defp access(%{annotations: %{"destructiveHint" => true}}), do: {"delete", "Deletes"}
  defp access(_tool), do: {"write", "Writes"}

  # What to run or to copy into a configuration file, to declare the server with a token
  defp snippets(url) do
    headers = %{"x-api-key" => "TOKEN"}

    [
      {"Claude Code, in a terminal",
       "claude mcp add --transport http premiere-ecoute #{url} \\\n  --header \"x-api-key: TOKEN\""},
      {"Cursor, in ~/.cursor/mcp.json", json(%{mcpServers: %{"premiere-ecoute" => %{url: url, headers: headers}}})},
      {"VS Code, in .vscode/mcp.json", json(%{servers: %{"premiere-ecoute" => %{type: "http", url: url, headers: headers}}})},
      {"Codex, in ~/.codex/config.toml",
       "[mcp_servers.premiere-ecoute]\nurl = \"#{url}\"\nhttp_headers = { \"x-api-key\" = \"TOKEN\" }"},
      {"Gemini CLI, in ~/.gemini/settings.json", json(%{mcpServers: %{"premiere-ecoute" => %{httpUrl: url, headers: headers}}})}
    ]
  end

  defp json(value), do: Jason.encode!(value, pretty: true)

  # Required fields first
  defp fields(%{input_schema: schema}) do
    required = Map.get(schema, "required", [])

    schema["properties"]
    |> Enum.map(fn {name, field} -> Map.merge(field, %{"name" => name, "required" => name in required}) end)
    |> Enum.sort_by(&{!&1["required"], &1["name"]})
  end

  # The required fields, or the first one of a tool that requires none
  defp example(tool) do
    fields = fields(tool)
    shown = with [] <- Enum.filter(fields, & &1["required"]), do: Enum.take(fields, 1)
    arguments = Map.new(shown, &{&1["name"], Map.get(@examples, &1["name"], &1["type"])})

    json(%{name: tool.name, arguments: arguments})
  end
end
