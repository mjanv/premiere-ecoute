defmodule PremiereEcouteWeb.Oauth.RedirectUriPolicyTest do
  @moduledoc false

  use PremiereEcouteWeb.ConnCase, async: true

  defp register(redirect_uris) do
    post(build_conn(), ~p"/oauth/register", %{"client_name" => "App", "redirect_uris" => redirect_uris})
  end

  test "accepts https, loopback http and app schemes" do
    for uri <- [
          "https://claude.ai/api/mcp/auth_callback",
          "http://localhost:33418/callback",
          "http://127.0.0.1:6274/oauth/callback",
          "http://[::1]:8000/callback",
          "cursor://anysphere.cursor-mcp/oauth/callback"
        ] do
      assert register([uri]).status == 201, uri
    end
  end

  test "rejects uris that would leak the code or run a script" do
    for uri <- [
          "http://phish.example/callback",
          "http://localhost.phish.example/callback",
          "javascript://claude.ai/%0Aalert(1)",
          "data://text/html,hello",
          "file://host/etc/passwd"
        ] do
      conn = register(["https://claude.ai/cb", uri])
      assert json_response(conn, 400)["error"] == "invalid_redirect_uri", uri
    end
  end

  test "rejects a redirect_uris that is not a list of strings" do
    for value <- ["https://claude.ai/cb", [1], [nil]] do
      assert register(value).status == 400
    end
  end
end
