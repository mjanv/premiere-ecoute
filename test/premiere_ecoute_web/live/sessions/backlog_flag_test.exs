defmodule PremiereEcouteWeb.Sessions.BacklogFlagTest do
  @moduledoc "The backlog and its planning as long as the feature flag `backlog` is off for a streamer."

  use PremiereEcouteWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Hermes.Server.Frame
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcouteCore.FeatureFlag
  alias PremiereEcouteWeb.Mcp.Server

  setup %{conn: conn} do
    user = user_fixture(%{role: :streamer, spotify: %{user_id: "spotify_user_123", username: "spotifyuser"}})
    for flag <- [:listening_sessions, :listening_session_album], do: FeatureFlag.enable(flag, for_actor: user)

    {:ok, pick} = Backlog.add_entry(user.id, %{album_id: "disco", name: "Discovery", artist: "Daft Punk"})
    {:ok, pick} = Backlog.plan_entry(user.id, pick.id, Date.utc_today())
    {:ok, user} = Backlog.publish_planning(user, true)

    {:ok, conn: log_in_user(conn, user), user: user, pick: pick}
  end

  defp enable(user), do: FeatureFlag.enable(:backlog, for_actor: user)

  test "its pages lead to the sessions", %{conn: conn, user: user} do
    for path <- ["/sessions/backlog", "/sessions/backlog/planning"] do
      assert {:error, {:redirect, %{to: "/sessions"}}} = live(conn, path)
    end

    enable(user)
    for path <- ["/sessions/backlog", "/sessions/backlog/planning"], do: assert({:ok, _view, _html} = live(conn, path))
  end

  test "nothing links to it", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, "/sessions")
    refute has_element?(view, "a[href^='/sessions/backlog']")
    {:ok, view, _html} = live(conn, "/home")
    refute has_element?(view, "#home-ready")

    enable(user)
    {:ok, view, _html} = live(conn, "/sessions")
    assert has_element?(view, ".page-header a[href='/sessions/backlog']")
    {:ok, view, _html} = live(conn, "/home")
    assert has_element?(view, "#home-ready")
  end

  test "a new session has no album from it", %{conn: conn, user: user, pick: pick} do
    {:ok, view, _html} = live(conn, "/sessions/new?entry=#{pick.id}")
    refute has_element?(view, "#album-search-form")
    view |> element("[phx-value-source=album]") |> render_click()
    assert has_element?(view, "#album-search-form")
    refute has_element?(view, "[phx-click=open_backlog]")

    enable(user)
    {:ok, view, _html} = live(conn, "/sessions/new")
    view |> element("[phx-value-source=album]") |> render_click()
    assert has_element?(view, "[phx-click=open_backlog]")
  end

  test "viewers neither see the planning nor add albums", %{user: user} do
    assert {:error, {:redirect, %{to: "/"}}} = live(build_conn(), "/sessions/#{user.username}/planning")
    assert build_conn() |> get("/sessions/#{user.username}/planning.ics") |> response(404)

    {:ok, view, _html} = live(build_conn(), "/sessions/#{user.username}/backlog")
    assert has_element?(view, "#submissions-closed")
  end

  test "the API and the MCP tools refuse", %{user: user} do
    token = PremiereEcoute.Accounts.generate_user_api_token(user)
    conn = build_conn() |> put_req_header("authorization", "Bearer #{token}") |> get("/api/backlog")
    assert json_response(conn, 403)["error"] =~ "not enabled"

    frame = Frame.assign(Frame.new(), :current_user, user)
    request = %{"method" => "tools/call", "params" => %{"name" => "list_backlog", "arguments" => %{}}}
    assert {:reply, %{"isError" => true, "content" => [%{"text" => text}]}, _frame} = Server.handle_request(request, frame)
    assert text =~ "not enabled"
  end

  test "its albums are not looked for on Spotify", %{user: user} do
    {:ok, pick} = Backlog.add_entry(user.id, %{artist: "Rosalía", name: "Lux"})
    {:ok, _pick} = Backlog.plan_entry(user.id, pick.id, ~D[2027-05-14])

    assert Backlog.due_for_search(~U[2027-05-14 06:00:00Z]) == []
    enable(user)
    assert [_entry] = Backlog.due_for_search(~U[2027-05-14 06:00:00Z])
  end
end
