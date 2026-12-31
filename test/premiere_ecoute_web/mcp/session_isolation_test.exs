defmodule PremiereEcouteWeb.Mcp.SessionIsolationTest do
  # The MCP server is one named process shared by every client.
  use PremiereEcouteWeb.ConnCase, async: false

  import PremiereEcoute.AccountsFixtures

  alias PremiereEcoute.Accounts.User.Token

  setup do
    start_supervised!({PremiereEcouteWeb.Mcp.Server, transport: {:streamable_http, start: true}})

    alice = user_fixture()
    bob = user_fixture()

    %{
      alice: alice,
      bob: bob,
      alice_key: Token.generate_user_api_token(alice),
      bob_key: Token.generate_user_api_token(bob)
    }
  end

  test "each request runs as the user of its own credentials", context do
    %{alice: alice, bob: bob, alice_key: alice_key, bob_key: bob_key} = context

    alice_session = connect(alice_key)
    assert profile_id(alice_key, alice_session) == alice.id

    bob_session = connect(bob_key)
    assert profile_id(alice_key, alice_session) == alice.id
    assert profile_id(bob_key, bob_session) == bob.id
    assert profile_id(alice_key, alice_session) == alice.id
  end

  test "a session id does not carry the identity of the user who opened it", context do
    %{bob: bob, alice_key: alice_key, bob_key: bob_key} = context

    alice_session = connect(alice_key)

    assert profile_id(bob_key, alice_session) == bob.id
  end

  defp connect(api_key) do
    conn =
      post_mcp(api_key, nil, %{
        jsonrpc: "2.0",
        id: 1,
        method: "initialize",
        params: %{protocolVersion: "2025-06-18", capabilities: %{}, clientInfo: %{name: "test", version: "1"}}
      })

    [session_id] = get_resp_header(conn, "mcp-session-id")
    post_mcp(api_key, session_id, %{jsonrpc: "2.0", method: "notifications/initialized"})

    session_id
  end

  defp profile_id(api_key, session_id) do
    request = %{jsonrpc: "2.0", id: 2, method: "resources/read", params: %{uri: "user://me/profile"}}

    %{"result" => %{"contents" => [%{"text" => text}]}} =
      api_key |> post_mcp(session_id, request) |> Map.fetch!(:resp_body) |> Jason.decode!()

    Jason.decode!(text)["id"]
  end

  defp post_mcp(api_key, session_id, body) do
    conn =
      build_conn()
      |> put_req_header("content-type", "application/json")
      |> put_req_header("accept", "application/json, text/event-stream")
      |> put_req_header("x-api-key", api_key)

    conn = if session_id, do: put_req_header(conn, "mcp-session-id", session_id), else: conn

    post(conn, "/mcp", Jason.encode!(body))
  end
end
