defmodule PremiereEcouteWeb.HomepageLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Phoenix.HTML, only: [html_escape: 1, safe_to_string: 1]
  import PremiereEcoute.Gettext

  alias PremiereEcoute.Apis.MusicProvider.DeezerApi.Mock, as: DeezerApi
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Sessions.ListeningSession

  describe "homepage" do
    test "displays the homepage", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/")

      # Titles
      assert html =~ "Premiere Ecoute"

      assert html =~
               gettext(
                 "Share and discover music with our audience. Start listening sessions, rate albums, and share playlists to unveil new gems."
               )

      # Twitch login buttons — html_escape handles the apostrophe in "I'm a Twitch"
      assert html =~ gettext("I'm a Twitch") |> html_escape() |> safe_to_string()
      assert html =~ gettext("streamer")
      assert html =~ gettext("viewer")

      # Feature previews
      assert html =~ gettext("Listening Sessions")
      assert html =~ gettext("Retrospective")
      assert html =~ gettext("Collections")
      assert html =~ gettext("Host album release listening sessions and let your chat votes for every track")
      assert html =~ gettext("Global retros for streamers and personal recaps for every viewer to review your year")
      assert html =~ gettext("Build a playlist with your chat: keep a track, reject it, or settle it with a duel")
    end

    test "displays Twitch login buttons with correct links", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/")

      assert lv |> element("a[href='#{~p"/auth/twitch?role=streamer"}']") |> has_element?()
      assert lv |> element("a[href='#{~p"/auth/twitch?role=viewer"}']") |> has_element?()
    end

    test "tells when the Twitch login failed", %{conn: conn} do
      conn = get(conn, ~p"/auth/twitch/callback?error=access_denied")
      assert redirected_to(conn) == ~p"/"

      {:ok, lv, _html} = live(conn, ~p"/")

      assert lv |> element("[role=alert]", "Twitch authentication failed") |> has_element?()
    end

    test "tells when the registration was not completed", %{conn: conn} do
      conn = get(conn, ~p"/auth/twitch/complete")
      assert redirected_to(conn) == ~p"/"

      {:ok, lv, _html} = live(conn, ~p"/")

      assert lv |> element("#flash-error", "All terms must be accepted") |> has_element?()
    end

    test "does not repeat that a protected page needs a login", %{conn: conn} do
      conn = get(conn, ~p"/sessions")
      assert redirected_to(conn) == ~p"/"

      {:ok, lv, _html} = live(conn, ~p"/")

      refute has_element?(lv, "#flash-error")
    end
  end

  describe "a click on a cover of the wall" do
    setup do
      test = self()

      stub(DeezerApi, :get_track_preview, fn _artist, name ->
        send(test, {:lookup, name})
        {:ok, "https://preview/#{name}"}
      end)

      {:ok, album} = Album.create(album_fixture(%{cover_url: "http://example.com/cover.jpg"}))
      {:ok, %{album: album}}
    end

    defp listened(album, visibility) do
      {:ok, session} = ListeningSession.create(%{user_id: user_fixture().id, album_id: album.id, visibility: visibility})
      {:ok, session} = ListeningSession.start(session)
      {:ok, _session} = ListeningSession.stop(session)
    end

    test "plays the opening tracks of its album", %{conn: conn, album: album} do
      listened(album, :public)
      first = Enum.min_by(album.tracks, & &1.track_number).name

      {:ok, lv, _html} = live(conn, ~p"/")
      render_hook(lv, "listen", %{"key" => album.id})

      assert_reply lv, %{tracks: [%{number: 1, name: ^first, url: "https://preview/" <> ^first} | _]}
    end

    test "plays nothing for an album that is not on the wall", %{conn: conn, album: album} do
      listened(album, :private)

      {:ok, lv, _html} = live(conn, ~p"/")
      render_hook(lv, "listen", %{"key" => album.id})

      assert_reply lv, %{tracks: []}
      refute_received {:lookup, _}
    end
  end
end
