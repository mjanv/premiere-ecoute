defmodule PremiereEcouteWeb.Docs.McpLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PremiereEcouteWeb.Mcp.Server

  describe "/docs/mcp" do
    test "gives the address of the server without an account", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/docs/mcp")

      assert has_element?(lv, "#mcp-url", PremiereEcouteWeb.Endpoint.url() <> "/mcp")
    end

    test "gives the address and the commands in one block, in English whatever the locale", %{conn: conn} do
      {:ok, lv, html} = live(conn, ~p"/docs/mcp")

      for command <- ["claude mcp add", "mcpServers", ~s("servers"), "[mcp_servers.premiere-ecoute]", "httpUrl"] do
        assert has_element?(lv, "#connect .apidoc-text pre", command)
      end

      refute has_element?(lv, "#connect .apidoc-code pre")
      assert has_element?(lv, ".apidoc[lang=en] h1", "MCP reference")
      refute html =~ "claude.ai"
    end

    test "lists every tool, resource and prompt of the server", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/docs/mcp")

      for tool <- Server.__components__(:tool) do
        assert has_element?(lv, "#tool-#{tool.name}")

        for {field, _schema} <- tool.input_schema["properties"] do
          assert has_element?(lv, "#tool-#{tool.name} code", field)
        end
      end

      for resource <- Server.__components__(:resource), do: assert(has_element?(lv, "#resource-#{resource.name}", resource.uri))
      for prompt <- Server.__components__(:prompt), do: assert(has_element?(lv, "#prompt-#{prompt.name}"))
    end
  end

  describe "footer" do
    test "links to the MCP reference", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/changelog")

      assert has_element?(lv, "footer a[href='/docs/mcp']", "MCP")
    end
  end
end
