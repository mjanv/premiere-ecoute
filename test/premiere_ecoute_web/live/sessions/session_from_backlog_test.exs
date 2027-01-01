defmodule PremiereEcouteWeb.Sessions.SessionFromBacklogTest do
  use PremiereEcouteWeb.ConnCase, async: false

  import Hammox
  import Phoenix.LiveViewTest

  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Sessions.Backlog

  setup :verify_on_exit!

  setup %{conn: conn} do
    user = user_fixture(%{role: :streamer, spotify: %{user_id: "spotify_user_123", username: "spotifyuser"}})
    PremiereEcouteCore.FeatureFlag.enable(:backlog, for_actor: user)
    FunWithFlags.enable(:listening_session_album)
    on_exit(fn -> FunWithFlags.disable(:listening_session_album) end)

    {:ok, conn: log_in_user(conn, user), user: user}
  end

  defp add(user, attrs) do
    {:ok, pick} = Backlog.add_entry(user.id, attrs)
    pick
  end

  defp ready(user, name), do: add(user, %{album_id: "id-#{name}", name: name, artist: "Daft Punk"})

  defp plan(user, pick, date) do
    {:ok, pick} = Backlog.plan_entry(user.id, pick.id, date)
    pick
  end

  defp album(id, name, artist \\ "Daft Punk") do
    album_fixture(%{provider_ids: %{spotify: id}, name: name, artists: [%Artist{name: artist}]}) |> Album.put_artist()
  end

  defp open(conn) do
    {:ok, view, _html} = live(conn, ~p"/sessions/new")
    view |> element("button[phx-value-source='album']") |> render_click()
    view
  end

  defp open_backlog(conn) do
    view = open(conn)
    view |> element("button[phx-click=open_backlog]") |> render_click()
    view
  end

  test "keeps the search at the centre: the backlog opens from a button", %{conn: conn, user: user} do
    plan(user, ready(user, "Tonight"), Date.utc_today())
    ready(user, "Someday")

    view = open(conn)
    assert has_element?(view, "#album-search-form")
    refute render(view) =~ "Tonight"
    refute render(view) =~ "Someday"

    view |> element("button[phx-click=open_backlog]") |> render_click()
    assert has_element?(view, "#backlog-modal")
    view |> element("#backlog-modal a[href='/sessions/backlog']") |> has_element?() |> assert()
  end

  test "the backlog has the plan of the day apart, then the rest", %{conn: conn, user: user} do
    plan(user, ready(user, "Tonight"), Date.utc_today())
    plan(user, ready(user, "Later"), Date.add(Date.utc_today(), 10))
    ready(user, "Someday")

    view = open_backlog(conn)

    assert has_element?(view, "#today-plan", "Tonight")
    refute has_element?(view, "#today-plan", "Later")
    assert has_element?(view, "#from-backlog", "Someday")
    assert has_element?(view, "#from-backlog", "Later")
    refute has_element?(view, "#from-backlog", "Tonight")
  end

  test "the backlog is searched", %{conn: conn, user: user} do
    ready(user, "Discovery")
    ready(user, "Homework")

    view = open_backlog(conn)
    view |> form("#backlog-search") |> render_change(%{"query" => "homew"})

    assert has_element?(view, "#from-backlog", "Homework")
    refute has_element?(view, "#from-backlog", "Discovery")
  end

  test "an empty backlog says so", %{conn: conn} do
    view = open_backlog(conn)

    assert has_element?(view, "#backlog-modal", "Your backlog is empty")
    refute has_element?(view, "button[phx-click=spin_wheel]")
  end

  test "one click chooses the album and closes the backlog", %{conn: conn, user: user} do
    pick = ready(user, "Discovery")
    expect(SpotifyApi.Mock, :get_album, fn "id-Discovery" -> {:ok, album("id-Discovery", "Discovery")} end)

    view = open_backlog(conn)
    view |> element("#choose-#{pick.id}") |> render_click()
    render_async(view)

    refute has_element?(view, "#backlog-modal")
    assert has_element?(view, "#selected-album", "Discovery")
    assert has_element?(view, "#step-3")
  end

  test "an album is drawn at random, then used", %{conn: conn, user: user} do
    ready(user, "Discovery")
    expect(SpotifyApi.Mock, :get_album, fn "id-Discovery" -> {:ok, album("id-Discovery", "Discovery")} end)

    view = open_backlog(conn)
    view |> element("button", "Random") |> render_click()
    render_async(view, 3_000)
    assert has_element?(view, "#random-pick", "Discovery")

    view |> element("#random-pick button", "Use this album") |> render_click()
    render_async(view)

    refute has_element?(view, "#backlog-modal")
    assert has_element?(view, "#selected-album", "Discovery")
  end

  test "opens with an entry chosen elsewhere", %{conn: conn, user: user} do
    pick = ready(user, "Discovery")
    expect(SpotifyApi.Mock, :get_album, fn "id-Discovery" -> {:ok, album("id-Discovery", "Discovery")} end)

    {:ok, view, _html} = live(conn, ~p"/sessions/new?#{[entry: pick.id]}")
    render_async(view)

    assert has_element?(view, "#selected-album", "Discovery")
    assert has_element?(view, "#step-3")
  end

  test "asks which album it is when it is not known, and remembers it", %{conn: conn, user: user} do
    pick = add(user, %{artist: "Rosalía", name: "Lux", release: "2027"})
    expect(SpotifyApi.Mock, :search_albums, fn "Rosalía Lux" -> {:ok, [album("lux", "LUX", "ROSALÍA")]} end)
    expect(SpotifyApi.Mock, :get_album, fn "lux" -> {:ok, album("lux", "LUX", "ROSALÍA")} end)

    {:ok, view, _html} = live(conn, ~p"/sessions/new?#{[entry: pick.id]}")
    render_async(view)
    refute has_element?(view, "#selected-album")

    view |> element("#pick-match button", "LUX") |> render_click()
    render_async(view)

    assert has_element?(view, "#selected-album", "LUX")
    refute has_element?(view, "#pick-match")
    assert {:ok, %{album_id: "lux"}} = Backlog.get_entry(user.id, pick.id)
  end

  test "ignores an entry that is not theirs", %{conn: conn} do
    pick = ready(user_fixture(), "Not mine")

    for id <- [pick.id, "nope"] do
      {:ok, view, _html} = live(conn, ~p"/sessions/new?#{[entry: id]}")
      refute has_element?(view, "#step-2")
    end
  end

  test "the session started is the one of the entry", %{conn: conn, user: user} do
    pick = ready(user, "Discovery")
    stub(SpotifyApi.Mock, :get_album, fn "id-Discovery" -> {:ok, album("id-Discovery", "Discovery")} end)

    {:ok, view, _html} = live(conn, ~p"/sessions/new?#{[entry: pick.id]}")
    render_async(view)
    render_click(view, "vote_options_preset_change", %{"preset" => "0-10"})
    view |> element("button", "Start Listening Session") |> render_click()
    assert_redirect(view)

    assert {:ok, %{session_id: id}} = Backlog.get_entry(user.id, pick.id)
    assert is_integer(id)
  end
end
