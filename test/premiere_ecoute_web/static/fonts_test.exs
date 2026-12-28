defmodule PremiereEcouteWeb.Static.FontsTest do
  use PremiereEcouteWeb.ConnCase, async: true

  @stylesheet "/fonts/BricolageGrotesque/bricolage-grotesque.css"

  test "the font of the pages is served by the application, not by Google", %{conn: conn} do
    css = conn |> get(@stylesheet) |> response(200)

    refute css =~ "googleapis"
    refute css =~ "gstatic"

    for [_, path] <- Regex.scan(~r/url\("([^"]+)"\)/, css) do
      assert build_conn() |> get(path) |> response(200) |> String.starts_with?("wOF2")
    end
  end
end
