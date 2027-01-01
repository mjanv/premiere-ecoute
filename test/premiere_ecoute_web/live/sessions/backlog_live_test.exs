defmodule PremiereEcouteWeb.Sessions.BacklogLiveTest do
  use PremiereEcouteWeb.ConnCase, async: false

  import Hammox
  import Phoenix.LiveViewTest

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.ListeningSession

  @path "/sessions/backlog"

  setup :verify_on_exit!

  setup %{conn: conn} do
    user = user_fixture(%{role: :streamer})
    PremiereEcouteCore.FeatureFlag.enable(:backlog, for_actor: user)
    {:ok, conn: log_in_user(conn, user), user: user}
  end

  defp add(user, attrs) do
    {:ok, pick} = Backlog.add_entry(user.id, attrs)
    pick
  end

  defp ready(user, name \\ "Discovery"), do: add(user, %{album_id: "id-#{name}", name: name, artist: "Daft Punk"})

  defp album(id, name, artist) do
    album_fixture(%{provider_ids: %{spotify: id}, name: name, artists: [%Artist{name: artist}], release_date: ~D[2027-05-14]})
    |> Album.put_artist()
  end

  defp list(user), do: Backlog.list_for_user(user.id)

  describe "the list" do
    test "says what the page is for when it is empty", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, ".board-empty a", "Add an album")
    end

    test "is in groups: ready, by period of release, then without a date", %{conn: conn, user: user} do
      ready(user)
      add(user, %{artist: "Rosalía", name: "Lux", release: "2099-05-14"})
      add(user, %{artist: "Adele", name: "31", release: "2099-Q2"})
      add(user, %{artist: "Rihanna", release: "2099"})
      add(user, %{artist: "Frank Ocean"})

      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, "#group-ready", "Discovery")
      assert has_element?(view, "#group-2099-05", "May 14, 2099")
      assert has_element?(view, "#group-2099-Q2", "Q2 2099")
      assert has_element?(view, "#group-2099", "Album to come")
      assert has_element?(view, "#group-no-date", "Frank Ocean")
    end

    test "keeps what is done apart, closed, with a link to its session", %{conn: conn, user: user} do
      ready(user)
      {:ok, album} = Album.create(album_fixture(%{provider_ids: %{spotify: "id-Discovery"}}))
      session = session_fixture(%{user_id: user.id, album_id: album.id, status: :stopped, started_at: ~U[2026-12-30 20:00:00Z]})
      :ok = Backlog.link_session(ListeningSession.preload(session))

      {:ok, view, _html} = live(conn, @path)

      refute has_element?(view, "#group-ready")
      assert has_element?(view, "details#group-done:not([open]) a[href*='#{session.share_token}']", "Discovery")
    end

    test "filters by state and by text", %{conn: conn, user: user} do
      ready(user)
      add(user, %{artist: "Rosalía", name: "Lux", release: "2099"})

      {:ok, view, _html} = live(conn, @path)

      view |> element("button", "Coming") |> render_click()
      refute has_element?(view, "#group-ready")
      assert has_element?(view, "#group-2099", "Lux")

      view |> element("button", "All") |> render_click()
      view |> form("#backlog-search") |> render_change(%{"query" => "rosalia"})
      refute has_element?(view, "#group-ready")
      assert has_element?(view, "#group-2099", "Lux")
    end

    test "shows the year of the release next to the artist, when it is known", %{conn: conn, user: user} do
      out = add(user, %{album_id: "x", name: "Discovery", artist: "Daft Punk", release_date: ~D[2001-03-12]})
      coming = add(user, %{artist: "Rosalía", name: "Lux", release: "2099-Q2"})
      unknown = add(user, %{artist: "Frank Ocean", name: "Third"})

      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, "#pick-#{out.id}", "Daft Punk · 2001")
      assert has_element?(view, "#pick-#{coming.id}", "Rosalía · 2099")
      refute has_element?(view, "#pick-#{unknown.id}", "·")
    end

    test "filters by who added the albums", %{conn: conn, user: user} do
      ready(user)
      {:ok, _} = Backlog.add_viewer_entry(user.id, %{album_id: "x", name: "Homework", artist: "Daft Punk"}, "zed")

      {:ok, view, _html} = live(conn, @path)

      view |> element("button[phx-value-source=viewer]") |> render_click()
      assert has_element?(view, "#group-ready", "Homework")
      refute has_element?(view, "#group-ready", "Discovery")

      view |> element("button[phx-value-source=streamer]") |> render_click()
      refute has_element?(view, "#group-ready", "Homework")
      assert has_element?(view, "#group-ready", "Discovery")
    end

    test "leads to the planning", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, "header a[href='/sessions/backlog/planning']", "Planning")
    end

    test "shows what a viewer adds while it is open", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, @path)
      {:ok, _} = Backlog.add_viewer_entry(user.id, %{album_id: "x", name: "Homework", artist: "Daft Punk"}, "zed")

      assert has_element?(view, "#group-ready", "Homework")
      assert has_element?(view, "#group-ready", "zed")
    end

    test "only has the entries of its streamer", %{conn: conn} do
      ready(user_fixture(), "Not mine")

      {:ok, view, _html} = live(conn, @path)
      refute render(view) =~ "Not mine"
    end

    test "is for streamers only", %{} do
      conn = log_in_user(build_conn(), user_fixture(%{role: :viewer}))

      assert {:error, {:redirect, _}} = live(conn, @path)
    end
  end

  describe "adding an album" do
    test "from the Spotify search, in one click", %{conn: conn, user: user} do
      expect(SpotifyApi.Mock, :search_albums, fn "discovery" -> {:ok, [album("disco", "Discovery", "Daft Punk")]} end)

      {:ok, view, _html} = live(conn, @path)
      view |> element("header a", "Add an album") |> render_click()
      view |> form("#pick-search") |> render_change(%{"query" => "discovery"})
      render_async(view)
      view |> element("#pick-form button", "Discovery") |> render_click()

      assert_patch(view, @path)
      assert has_element?(view, "#group-ready", "Discovery")
      assert [%{album_id: "disco", artist: "Daft Punk", release_date: ~D[2027-05-14]}] = list(user)
    end

    test "that is not released, with a vague release", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, @path <> "?add")

      view |> element("button", "Not released yet?") |> render_click()
      view |> form("#pick-entry") |> render_change(%{"pick" => %{"precision" => "quarter"}})
      refute has_element?(view, "#pick-entry input[type=date]")

      view
      |> form("#pick-entry", %{"pick" => %{"artist" => "Rosalía", "name" => "Lux", "quarter" => "2", "year" => "2099"}})
      |> render_submit()

      assert has_element?(view, "#group-2099-Q2", "Lux")
      assert [%{artist: "Rosalía", release_precision: :quarter, release_date: ~D[2099-04-01]}] = list(user)
    end

    test "of an artist found on Spotify, without a title", %{conn: conn, user: user} do
      expect(SpotifyApi.Mock, :search_artists, fn "rihan" ->
        {:ok,
         [
           %Artist{
             name: "Rihanna",
             provider_ids: %{spotify: "5pKC"},
             images: [%Artist.Image{url: "https://i.scdn.co/image/r", height: 320, width: 320}]
           }
         ]}
      end)

      {:ok, view, _html} = live(conn, @path <> "?add")
      view |> element("button", "Not released yet?") |> render_click()
      view |> form("#pick-entry") |> render_change(%{"_target" => ["pick", "artist"], "pick" => %{"artist" => "rihan"}})
      render_async(view)
      view |> element("#pick-artists button", "Rihanna") |> render_click()
      view |> form("#pick-entry") |> render_change(%{"pick" => %{"precision" => "year"}})
      view |> form("#pick-entry", %{"pick" => %{"year" => "2099"}}) |> render_submit()

      assert [%{artist: "Rihanna", artist_id: "5pKC", name: nil, cover_url: "https://i.scdn.co/image/r"}] = list(user)
      assert has_element?(view, "#group-2099", "Album to come")
    end

    test "mentions what is already expected of the artist", %{conn: conn, user: user} do
      add(user, %{artist: "Rihanna", release: "2099"})
      stub(SpotifyApi.Mock, :search_artists, fn _ -> {:ok, []} end)

      {:ok, view, _html} = live(conn, @path <> "?add")
      view |> element("button", "Not released yet?") |> render_click()
      refute has_element?(view, "#pick-same-artist")

      view |> form("#pick-entry") |> render_change(%{"_target" => ["pick", "artist"], "pick" => %{"artist" => "rihanna"}})
      render_async(view)
      assert has_element?(view, "#pick-same-artist", "Album to come (2099)")
    end

    test "tells what is wrong", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, @path <> "?add")
      view |> element("button", "Not released yet?") |> render_click()
      html = view |> form("#pick-entry", %{"pick" => %{"artist" => ""}}) |> render_submit()

      assert html =~ "can&#39;t be blank"
      assert list(user) == []
    end

    test "tells when Spotify does not answer", %{conn: conn} do
      expect(SpotifyApi.Mock, :search_albums, fn _ -> {:error, "down"} end)

      {:ok, view, _html} = live(conn, @path <> "?add")
      view |> form("#pick-search") |> render_change(%{"query" => "discovery"})

      assert render_async(view) =~ "Search failed"
    end
  end

  describe "an entry" do
    test "is planned", %{conn: conn, user: user} do
      pick = ready(user)
      today = Date.utc_today()

      {:ok, view, _html} = live(conn, @path)
      view |> element("#pick-#{pick.id} a", "Plan") |> render_click()
      view |> form("#pick-plan", %{"date" => to_string(today)}) |> render_submit()

      assert [%{planned_on: ^today}] = list(user)
      assert has_element?(view, "#pick-#{pick.id} a[href='/sessions/new?entry=#{pick.id}']", "Start")
    end

    test "is changed", %{conn: conn, user: user} do
      pick = add(user, %{artist: "Rihanna", release: "2099"})

      {:ok, view, _html} = live(conn, @path <> "?entry=#{pick.id}")
      view |> element("#pick-details a", "Edit") |> render_click()

      view |> form("#pick-entry") |> render_change(%{"pick" => %{"precision" => "day"}})
      view |> form("#pick-entry", %{"pick" => %{"name" => "R9", "day" => "2099-05-14"}}) |> render_submit()

      assert [%{name: "R9", release_date: ~D[2099-05-14], release_precision: :day}] = list(user)
      assert has_element?(view, "#group-2099-05", "R9")
    end

    test "is removed", %{conn: conn, user: user} do
      pick = ready(user)

      {:ok, view, _html} = live(conn, @path <> "?entry=#{pick.id}")
      view |> element("#pick-details button", "Remove") |> render_click()

      assert list(user) == []
      refute has_element?(view, "#pick-details")
    end

    test "gets its album from Spotify", %{conn: conn, user: user} do
      pick = add(user, %{artist: "Rosalía", name: "Lux", release: "2099"})
      expect(SpotifyApi.Mock, :search_albums, fn "Rosalía Lux" -> {:ok, [album("lux", "LUX", "ROSALÍA")]} end)

      {:ok, view, _html} = live(conn, @path <> "?entry=#{pick.id}")
      view |> element("#pick-details button", "Find on Spotify") |> render_click()
      render_async(view)
      view |> element("#pick-match button", "LUX") |> render_click()

      assert [%{id: id, album_id: "lux", name: "LUX", release_date: ~D[2027-05-14], release_precision: :day}] = list(user)
      assert id == pick.id
      assert has_element?(view, "#group-ready", "LUX")
    end

    test "gets its album from a link", %{conn: conn, user: user} do
      pick = add(user, %{artist: "Rosalía", name: "Lux"})
      id = "7aJuG4TFXa2hmE4z1yxc3n"
      expect(SpotifyApi.Mock, :search_albums, fn _ -> {:ok, []} end)
      expect(SpotifyApi.Mock, :get_album, fn ^id -> {:ok, album(id, "LUX", "ROSALÍA")} end)

      {:ok, view, _html} = live(conn, @path <> "?entry=#{pick.id}")
      view |> element("#pick-details button", "Find on Spotify") |> render_click()
      assert render_async(view) =~ "Not on Spotify yet"

      view |> form("#pick-link", %{"link" => "nope"}) |> render_submit()
      assert has_element?(view, "#pick-match", "not the link of an album")

      view |> form("#pick-link", %{"link" => "https://open.spotify.com/album/#{id}"}) |> render_submit()
      render_async(view)

      assert [%{album_id: ^id}] = list(user)
    end

    test "of someone else does not open", %{conn: conn} do
      pick = ready(user_fixture())

      {:ok, view, _html} = live(conn, @path <> "?entry=#{pick.id}")
      refute has_element?(view, "#pick-details")

      {:ok, view, _html} = live(conn, @path <> "?entry=nope")
      refute has_element?(view, "#pick-details")
    end
  end

  describe "the submissions of viewers" do
    test "are out of the way until they are asked for", %{conn: conn, user: user} do
      {:ok, view, html} = live(conn, @path)
      refute html =~ "/sessions/#{user.username}/backlog"

      view |> element("header a[href='#{@path}?viewers']") |> render_click()
      assert has_element?(view, "#viewer-submissions #viewer-submit-url", "/sessions/#{user.username}/backlog")
    end

    test "are closed, then opened again", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, @path <> "?viewers")

      view |> element("#viewer-submissions button[role=switch][aria-checked=true]") |> render_click()
      refute has_element?(view, "#viewer-submit-url")
      refute Backlog.submissions_open?(Accounts.get_user!(user.id))

      view |> element("#viewer-submissions button[role=switch][aria-checked=false]") |> render_click()
      assert has_element?(view, "#viewer-submit-url")
      assert Backlog.submissions_open?(Accounts.get_user!(user.id))
    end

    test "the page of the viewers says when they are closed", %{user: user} do
      {:ok, view, _html} = live(build_conn(), ~p"/sessions/#{user.username}/backlog")
      assert has_element?(view, "#album-search-form")

      {:ok, _user} = Backlog.open_submissions(user, false)

      {:ok, view, _html} = live(build_conn(), ~p"/sessions/#{user.username}/backlog")
      assert has_element?(view, "#submissions-closed")
      refute has_element?(view, "#album-search-form")
    end

    test "the address shared before still leads to the page", %{user: user} do
      conn = get(build_conn(), "/sessions/#{user.username}/pick")

      assert redirected_to(conn, 301) == ~p"/sessions/#{user.username}/backlog"
    end

    test "a page that was open before they closed adds nothing", %{user: user} do
      expect(SpotifyApi.Mock, :search_albums, fn "discovery" -> {:ok, [album("disco", "Discovery", "Daft Punk")]} end)

      {:ok, view, _html} = live(build_conn(), ~p"/sessions/#{user.username}/backlog")
      view |> form("#album-search-form") |> render_change(%{"query" => "discovery"})
      render_async(view)
      view |> element("button[phx-click=select_album]") |> render_click()

      {:ok, _user} = Backlog.open_submissions(user, false)
      view |> form("form[phx-submit=submit_album]") |> render_submit()

      assert has_element?(view, "#submissions-closed")
      assert list(user) == []
    end
  end

  describe "removing several entries" do
    defp tick(view, pick), do: view |> element("#pick-#{pick.id} input[type=checkbox]") |> render_click()

    test "removes those that are ticked, once confirmed", %{conn: conn, user: user} do
      [first, second, kept] = for name <- ["One", "Two", "Three"], do: ready(user, name)

      {:ok, view, _html} = live(conn, @path)
      refute has_element?(view, "#selection")

      tick(view, first)
      tick(view, second)
      tick(view, kept)
      tick(view, kept)
      assert has_element?(view, "#selection", "2 albums selected")

      view |> element("#selection button", "Delete") |> render_click()
      assert has_element?(view, "#remove-modal", "Delete 2 albums?")
      assert length(list(user)) == 3

      view |> element("#remove-modal button", "Delete") |> render_click()
      assert [%{id: id}] = list(user)
      assert id == kept.id
      refute has_element?(view, "#selection")
      refute has_element?(view, "#remove-modal")
    end

    test "takes all those in sight, and cancels", %{conn: conn, user: user} do
      viewer = %{album_id: "v", name: "Viewed", artist: "Daft Punk"}
      {:ok, suggested} = Backlog.add_viewer_entry(user.id, viewer, "hello")
      mine = ready(user)

      {:ok, view, _html} = live(conn, @path)
      tick(view, suggested)
      tick(view, mine)
      view |> element("button[phx-click=filter_source]", "Viewers") |> render_click()
      assert has_element?(view, "#selection", "1 album selected")

      view |> element("button[phx-click=filter_source]", "Everyone") |> render_click()
      view |> element("#group-ready button", "Select all") |> render_click()
      assert has_element?(view, "#selection", "2 albums selected")

      view |> element("#selection button", "Cancel") |> render_click()
      refute has_element?(view, "#selection")
      assert length(list(user)) == 2
    end

    test "leaves what is done alone unless it is open, and keeps its session", %{conn: conn, user: user} do
      done = ready(user)
      waiting = ready(user, "Waiting")
      session = session_fixture(%{user_id: user.id, status: :stopped, started_at: DateTime.utc_now()})
      done |> Ecto.Changeset.change(session_id: session.id) |> PremiereEcoute.Repo.update!()

      {:ok, view, _html} = live(conn, @path)
      tick(view, waiting)
      view |> element("#group-ready button", "Select all") |> render_click()
      assert has_element?(view, "#selection", "1 album selected")

      view |> element("#group-done summary") |> render_click()
      tick(view, done)
      assert has_element?(view, "#group-done[open]")
      view |> element("#selection button", "Delete") |> render_click()
      view |> element("#remove-modal button", "Delete") |> render_click()

      assert list(user) == []
      assert ListeningSession.get(session.id)
    end
  end

  test "says in a label who suggested an album", %{conn: conn, user: user} do
    {:ok, pick} = Backlog.add_viewer_entry(user.id, %{album_id: "v", name: "Viewed", artist: "Daft Punk"}, "hello")

    {:ok, view, _html} = live(conn, @path)
    assert has_element?(view, "#pick-#{pick.id} .board-tag", "suggested by hello")
  end

  test "takes everything at once from above the list, done included when only that is shown", %{conn: conn, user: user} do
    done = ready(user)
    add(user, %{artist: "Frank Ocean"})
    session = session_fixture(%{user_id: user.id, status: :stopped, started_at: DateTime.utc_now()})
    done |> Ecto.Changeset.change(session_id: session.id) |> PremiereEcoute.Repo.update!()

    {:ok, view, _html} = live(conn, @path)
    view |> element("#group-no-date button", "Select all") |> render_click()
    assert has_element?(view, "#pick-#{hd(list(user)).id} input[checked]")
    assert has_element?(view, "#selection", "1 album selected")

    view |> element("button[phx-click=filter]", "Done") |> render_click()
    refute has_element?(view, "#selection")
    view |> element("#group-done button", "Select all") |> render_click()
    assert has_element?(view, "#selection", "1 album selected")
  end
end
