defmodule PremiereEcouteWeb.Mcp.ToolNamesTest do
  use ExUnit.Case, async: true

  alias PremiereEcouteWeb.Mcp.Server

  test "no two tools share a name" do
    names = Enum.map(Server.__components__(:tool), & &1.name)

    assert names -- Enum.uniq(names) == []
  end
end
