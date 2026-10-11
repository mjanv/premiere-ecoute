defmodule PremiereEcouteWeb.Sessions.SessionLiveReportTest do
  use PremiereEcouteWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.Retrospective.Report

  defp build_session(attrs) do
    user = user_fixture(%{role: :streamer})
    {:ok, album} = Album.create(album_fixture())
    {:ok, session} = ListeningSession.create(Map.merge(%{user_id: user.id, album_id: album.id}, attrs))
    {user, session}
  end

  describe "visibility" do
    test "redirects a viewer away from a private session", %{conn: conn} do
      {user, session} = build_session(%{visibility: :private})
      conn = log_in_user(conn, user_fixture())

      assert {:error, {:redirect, %{to: "/"}}} = live(conn, ~p"/sessions/#{user.username}/#{session.share_token}")
    end

    test "lets the owner open a private session", %{conn: conn} do
      {user, session} = build_session(%{visibility: :private})
      conn = log_in_user(conn, user)

      assert {:ok, _view, _html} = live(conn, ~p"/sessions/#{user.username}/#{session.share_token}")
    end
  end

  describe "report" do
    test "does not rewrite an already stored report on page view", %{conn: conn} do
      {user, session} = build_session(%{visibility: :public})
      {:ok, _} = Report.generate(session)

      PremiereEcoute.Repo.update_all(Report, set: [updated_at: ~N[2000-01-01 00:00:00]])

      conn = log_in_user(conn, user_fixture())
      {:ok, _view, _html} = live(conn, ~p"/sessions/#{user.username}/#{session.share_token}")

      assert Report.get_by(session_id: session.id).updated_at == ~N[2000-01-01 00:00:00]
    end

    test "generates a missing report once the socket is connected", %{conn: conn} do
      {user, session} = build_session(%{visibility: :public})
      assert Report.get_by(session_id: session.id) == nil

      conn = log_in_user(conn, user_fixture())
      {:ok, _view, _html} = live(conn, ~p"/sessions/#{user.username}/#{session.share_token}")

      assert %Report{} = Report.get_by(session_id: session.id)
    end
  end
end
