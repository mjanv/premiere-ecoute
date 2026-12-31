defmodule PremiereEcouteWeb.Oauth.ConnectorFlowTest do
  @moduledoc false

  # The whole path a browser connector such as claude.ai takes, over HTTP.
  use PremiereEcouteWeb.ConnCase, async: true

  alias PremiereEcouteWeb.Mcp.Server

  @redirect_uri "https://claude.ai/api/mcp/auth_callback"
  @verifier "AaypQFt5gKjNdyiPjJ6AQ1UDbPJtbym3Oa6OpwiRV0g"

  setup :register_and_log_in_user

  # The token controller is mocked in tests: this one goes through the real authorization server.
  setup do
    Mox.stub(Boruta.OauthMock, :token, &Boruta.Oauth.token/2)
    :ok
  end

  test "a public client gets a token and can refresh it", %{conn: conn, user: user} do
    client_id = register_client()
    tokens = authorize_and_exchange(conn, client_id)

    refreshed =
      token_request(%{
        "grant_type" => "refresh_token",
        "refresh_token" => tokens["refresh_token"],
        "client_id" => client_id
      })
      |> json_response(200)

    assert {:ok, authenticated} = Server.authenticate(nil, ["Bearer " <> refreshed["access_token"]])
    assert authenticated.id == user.id
  end

  defp register_client do
    build_conn()
    |> post(~p"/oauth/register", %{
      "client_name" => "Claude",
      "redirect_uris" => [@redirect_uri],
      "grant_types" => ["authorization_code", "refresh_token"],
      "token_endpoint_auth_method" => "none"
    })
    |> json_response(201)
    |> Map.fetch!("client_id")
  end

  defp authorize_and_exchange(conn, client_id) do
    query = %{
      "response_type" => "code",
      "client_id" => client_id,
      "redirect_uri" => @redirect_uri,
      "scope" => "mcp",
      "state" => "xyz",
      "code_challenge" => Base.url_encode64(:crypto.hash(:sha256, @verifier), padding: false),
      "code_challenge_method" => "S256"
    }

    location = conn |> post(~p"/oauth/authorize?#{query}", %{"approved" => "true"}) |> redirected_to()
    %{"code" => code} = URI.decode_query(URI.parse(location).query || URI.parse(location).fragment)

    token_request(%{
      "grant_type" => "authorization_code",
      "code" => code,
      "redirect_uri" => @redirect_uri,
      "client_id" => client_id,
      "code_verifier" => @verifier
    })
    |> json_response(200)
  end

  defp token_request(params) do
    build_conn()
    |> put_req_header("content-type", "application/x-www-form-urlencoded")
    |> post(~p"/oauth/token", URI.encode_query(params))
  end
end
