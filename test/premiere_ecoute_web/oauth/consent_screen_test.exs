defmodule PremiereEcouteWeb.Oauth.ConsentScreenTest do
  @moduledoc false

  use PremiereEcouteWeb.ConnCase, async: true

  alias Boruta.Ecto.Admin

  setup :register_and_log_in_user

  defp consent_page(conn, redirect_uri) do
    {:ok, client} = Admin.create_client(%{name: "Claude", redirect_uris: [redirect_uri], pkce: true})

    query = %{
      "response_type" => "code",
      "client_id" => client.id,
      "redirect_uri" => redirect_uri,
      "scope" => "mcp",
      "state" => "xyz",
      "code_challenge" => Base.url_encode64(:crypto.hash(:sha256, "verifier"), padding: false),
      "code_challenge_method" => "S256"
    }

    conn |> get(~p"/oauth/authorize?#{query}") |> html_response(200)
  end

  test "shows where the access is sent, not only the name the client chose", %{conn: conn} do
    html = consent_page(conn, "https://phish.example/callback")

    assert html =~ "phish.example"
    assert html =~ "The application chose its own name"
  end

  test "shows the scheme of an application redirect", %{conn: conn} do
    assert consent_page(conn, "cursor://anysphere.cursor-mcp/callback") =~ "cursor://anysphere.cursor-mcp"
  end

  test "says that the email address is shared", %{conn: conn} do
    assert consent_page(conn, "https://claude.ai/cb") =~ "email address"
  end
end
