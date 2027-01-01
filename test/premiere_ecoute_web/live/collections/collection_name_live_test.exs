defmodule PremiereEcouteWeb.Collections.CollectionNameLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import PremiereEcoute.Collections.CollectionSessionFixtures

  alias PremiereEcoute.Collections

  setup %{conn: conn} do
    user = user_fixture(%{role: :streamer, twitch: %{user_id: "#{System.unique_integer([:positive])}"}})

    %{conn: log_in_user(conn, user), user: user}
  end

  test "the streamer names a new collection", %{conn: conn, user: user} do
    origin = collection_library_playlist_fixture(user)
    destination = collection_library_playlist_fixture(user)

    {:ok, lv, _html} = live(conn, ~p"/collections/new")

    lv
    |> form("form[phx-submit=submit]",
      session: %{name: "Summer cleanup", origin_playlist_id: origin.id, destination_playlist_id: destination.id}
    )
    |> render_submit()

    assert [%{name: "Summer cleanup"}] = Collections.all_sessions_for_user(user)
  end

  test "the list shows the name and both playlists", %{conn: conn, user: user} do
    session = collection_session_fixture(user, %{name: "Summer cleanup"})

    {:ok, lv, _html} = live(conn, ~p"/collections")
    row = lv |> element("#collection-#{session.id}") |> render()

    assert row =~ "Summer cleanup"
    assert row =~ "Origin Playlist to Destination Playlist"
  end

  test "the page of a collection shows its name", %{conn: conn, user: user} do
    session = collection_session_fixture(user, %{name: "Summer cleanup"})

    {:ok, _lv, html} = live(conn, ~p"/collections/#{session.id}")

    assert html =~ "Summer cleanup"
    assert html =~ "Origin Playlist → Destination Playlist"
  end
end
