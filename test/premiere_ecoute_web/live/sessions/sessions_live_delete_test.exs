defmodule PremiereEcouteWeb.Sessions.SessionsLiveDeleteTest do
  use PremiereEcouteWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Discography.Playlist
  alias PremiereEcoute.Sessions.ListeningSession

  describe "deleting a session on a shared playlist" do
    test "keeps the playlist and the other user's session", %{conn: conn} do
      user = user_fixture(%{role: :streamer})
      other = user_fixture(%{role: :streamer})
      {:ok, playlist} = Playlist.create(playlist_fixture(%{title: "Shared", tracks: []}))

      {:ok, mine} = ListeningSession.create(%{user_id: user.id, source: :playlist, playlist_id: playlist.id})
      {:ok, theirs} = ListeningSession.create(%{user_id: other.id, source: :playlist, playlist_id: playlist.id})

      {:ok, view, _html} = live(log_in_user(conn, user), ~p"/sessions")

      render_click(view, "delete_session", %{"session_id" => to_string(mine.id)})
      render_click(view, "confirm_delete", %{})

      assert ListeningSession.get(mine.id) == nil
      assert %ListeningSession{} = ListeningSession.get(theirs.id)
      assert %Playlist{} = Playlist.get(playlist.id)
    end
  end

  test "the database refuses to delete a playlist still used by a session" do
    user = user_fixture(%{role: :streamer})
    {:ok, playlist} = Playlist.create(playlist_fixture(%{title: "Used", tracks: []}))
    {:ok, session} = ListeningSession.create(%{user_id: user.id, source: :playlist, playlist_id: playlist.id})

    assert_raise Ecto.ConstraintError, fn -> Playlist.delete(playlist) end
    assert %ListeningSession{} = ListeningSession.get(session.id)
  end
end
