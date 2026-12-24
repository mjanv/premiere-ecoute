defmodule PremiereEcouteWeb.LoginReturnTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import PremiereEcoute.Discography.SingleFixtures

  alias PremiereEcoute.ApiMock
  alias PremiereEcoute.Apis.Streaming.TwitchApi
  alias PremiereEcoute.Discography.Single
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcouteCore.FeatureFlag

  setup {Req.Test, :verify_on_exit!}

  describe "a visitor who is not logged in" do
    for path <- [
          "/sessions/streamer/token123?return_to=%2Fhome",
          "/sessions",
          "/sessions/new",
          "/sessions/retrospective?year=2026",
          "/sessions/retrospective/votes",
          "/playlists/1",
          "/collections/1",
          "/festivals/new",
          "/studio/podcasts",
          "/admin/users",
          "/wrapped/2026",
          "/wrapped/2026/streamers/streamer?card=last",
          "/agenda/new",
          "/agenda/1/edit"
        ] do
      test "has #{path} remembered for after the login", %{conn: conn} do
        conn = get(conn, unquote(path))

        assert redirected_to(conn) == ~p"/"
        assert get_session(conn, :user_return_to) == unquote(path)
      end
    end

    test "still opens the public pages and overlays of these sections", %{conn: conn} do
      FeatureFlag.enable(:agenda)
      streamer = user_fixture(%{role: :streamer})

      for path <- [
            ~p"/sessions/overlay/#{streamer.username}",
            ~p"/sessions/overlay/#{streamer.username}/clip",
            ~p"/sessions/#{streamer.username}/backlog",
            ~p"/collections/overlay/#{streamer.username}",
            ~p"/admin/donations/overlay",
            ~p"/agenda"
          ] do
        conn = get(conn, path)

        assert html_response(conn, 200)
        refute get_session(conn, :user_return_to)
      end
    end
  end

  describe "a retrospective" do
    defp retrospective(streamer, visibility) do
      {:ok, single} = single_fixture(%{provider_ids: %{spotify: "spotify_id"}}) |> Single.create()

      {:ok, session} =
        ListeningSession.create(%{user_id: streamer.id, source: :track, single_id: single.id, visibility: visibility})

      {:ok, session} = ListeningSession.start(session)
      {:ok, session} = ListeningSession.stop(session)

      "/sessions/#{streamer.username}/#{session.share_token}/retrospective"
    end

    setup do
      {:ok, streamer: user_fixture(%{role: :streamer})}
    end

    test "is remembered when it turns the visitor away", %{conn: conn, streamer: streamer} do
      path = retrospective(streamer, :private)
      conn = get(conn, path)

      assert redirected_to(conn) == ~p"/"
      assert get_session(conn, :user_return_to) == path
    end

    test "still opens without a login when it is public", %{conn: conn, streamer: streamer} do
      assert conn |> get(retrospective(streamer, :public)) |> html_response(200)
    end

    test "is not remembered for a logged-in user", %{conn: conn, streamer: streamer} do
      conn = conn |> log_in_user(user_fixture()) |> get(retrospective(streamer, :private))

      assert redirected_to(conn) == ~p"/"
      refute get_session(conn, :user_return_to)
    end
  end

  test "the Twitch login leads back to the page the visitor asked for", %{conn: conn} do
    user_fixture(%{email: "not-real@email.com"})
    path = "/sessions/streamer/token123?return_to=%2Fhome"

    # The homepage is where the visitor picks a Twitch login
    conn = conn |> get(path) |> get(~p"/")
    assert html_response(conn, 200)

    ApiMock.expect(TwitchApi,
      path: {:post, "/oauth2/token"},
      response: "twitch_api/accounts/authorization_code/response.json",
      status: 200
    )

    ApiMock.expect(TwitchApi,
      path: {:get, "/helix/users"},
      response: "twitch_api/users/get_users/response.json",
      status: 200
    )

    conn = get(conn, ~p"/auth/twitch?role=viewer")
    state = get_session(conn, :twitch_oauth_state)
    conn = get(conn, ~p"/auth/twitch/callback?code=code&state=#{state}")

    assert redirected_to(conn) == path
    assert get_session(conn, :user_token)
  end
end
