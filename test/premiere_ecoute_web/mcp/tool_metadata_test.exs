defmodule PremiereEcouteWeb.Mcp.ToolMetadataTest do
  use ExUnit.Case, async: true

  alias PremiereEcouteWeb.Mcp.Server

  test "every tool field is described" do
    missing =
      for tool <- Server.__components__(:tool),
          {field, schema} <- tool.input_schema["properties"],
          schema["description"] in [nil, ""],
          do: "#{tool.name}.#{field}"

    assert missing == []
  end

  test "every tool says whether it only reads" do
    missing = for tool <- Server.__components__(:tool), not is_boolean(tool.annotations["readOnlyHint"]), do: tool.name

    assert missing == []
  end
end
