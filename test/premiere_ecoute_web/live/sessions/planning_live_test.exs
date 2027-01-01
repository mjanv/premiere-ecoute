defmodule PremiereEcouteWeb.Sessions.PlanningLiveTest do
  use PremiereEcouteWeb.ConnCase, async: false

  import Hammox
  import Phoenix.LiveViewTest

  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.ListeningSession

  @path "/sessions/backlog/planning"

  setup :verify_on_exit!

  setup %{conn: conn} do
    user = user_fixture(%{role: :streamer})
    PremiereEcouteCore.FeatureFlag.enable(:backlog, for_actor: user)
    today = Date.utc_today()
    # A day to come whose month is the one of the page that `open/3` asks for
    {:ok, conn: log_in_user(conn, user), user: user, today: today, soon: Date.add(today, 3)}
  end

  defp ready(user, name, date \\ nil) do
    add(user, %{album_id: "id-#{name}", name: name, artist: "Daft Punk"}, date)
  end

  defp add(user, attrs, date \\ nil) do
    {:ok, pick} = Backlog.add_entry(user.id, attrs)
    {:ok, pick} = if date, do: Backlog.plan_entry(user.id, pick.id, date), else: {:ok, pick}
    pick
  end

  defp month(date), do: Calendar.strftime(date, "%Y-%m")

  defp open(conn, date, params \\ %{}) do
    {:ok, view, _html} = live(conn, "#{@path}?#{URI.encode_query(Map.put(params, "month", month(date)))}")
    view
  end

  defp on(date), do: "#planning-month [data-day='#{date}']"
  defp planned(user, pick), do: user.id |> Backlog.get_entry(pick.id) |> then(fn {:ok, pick} -> pick.planned_on end)

  describe "the month" do
    test "is the current one, with the day framed, and has arrows", %{conn: conn, today: today} do
      {:ok, view, _html} = live(conn, @path)
      assert has_element?(view, "#{on(today)}.month-day-today")

      view |> element("button[phx-value-direction=next]") |> render_click()
      assert_patch(view, "#{@path}?month=#{today |> Date.end_of_month() |> Date.add(1) |> month()}")
      refute has_element?(view, ".month-day-today")
    end

    test "shows the albums on their day, in their order", %{conn: conn, user: user, soon: soon} do
      ready(user, "First", soon)
      ready(user, "Second", soon)

      view = open(conn, soon)

      assert has_element?(view, "#{on(soon)} [data-pick]:nth-of-type(1)[title*='First']")
      assert has_element?(view, "#{on(soon)} [data-pick][title*='Second']")
    end

    test "keeps what was listened to on its day, without moving it", %{conn: conn, user: user} do
      ready(user, "Discovery")
      {:ok, album} = Album.create(album_fixture(%{provider_ids: %{spotify: "id-Discovery"}}))
      session = session_fixture(%{user_id: user.id, album_id: album.id, status: :stopped, started_at: ~U[2026-11-12 20:00:00Z]})
      :ok = Backlog.link_session(ListeningSession.preload(session))

      view = open(conn, ~D[2026-11-12])

      assert has_element?(view, "#{on(~D[2026-11-12])} a[title*='Discovery']")
      refute has_element?(view, "#{on(~D[2026-11-12])} [data-pick]")
    end

    test "marks what is not out by its day", %{conn: conn, user: user, soon: soon} do
      add(user, %{artist: "Rosalía", name: "Lux", release: to_string(Date.add(soon, 5))}, soon)

      view = open(conn, soon)
      assert has_element?(view, "#{on(soon)} .month-item-warning[title*='Planned before its release']")
    end

    test "ignores a month that is not one", %{conn: conn, today: today} do
      {:ok, view, _html} = live(conn, @path <> "?month=nope")
      assert has_element?(view, on(today))
    end

    test "is private", %{conn: conn, soon: soon} do
      ready(user_fixture(), "Not mine", soon)

      refute render(open(conn, soon)) =~ "Not mine"
      assert {:error, {:redirect, _}} = live(log_in_user(build_conn(), user_fixture(%{role: :viewer})), @path)
      assert {:error, {:redirect, _}} = live(build_conn(), @path)
    end
  end

  describe "beside the month" do
    test "what is not planned, apart from what was not streamed", %{conn: conn, user: user, today: today, soon: soon} do
      ready(user, "Free")
      ready(user, "Planned", soon)
      ready(user, "Missed", Date.add(today, -1))
      add(user, %{artist: "Rihanna", release: "2099"})

      view = open(conn, soon)

      assert has_element?(view, "#planning-missed", "Missed")
      assert has_element?(view, "#planning-ready", "Free")
      refute has_element?(view, "#planning-ready", "Planned")
      assert has_element?(view, "#planning-coming", "Rihanna")
    end

    test "what was not streamed is removed, or planned again", %{conn: conn, user: user, today: today, soon: soon} do
      pick = ready(user, "Missed", Date.add(today, -1))
      gone = ready(user, "Gone", Date.add(today, -2))

      view = open(conn, soon)
      view |> element("#missed-#{gone.id} button", "Remove") |> render_click()
      assert {:error, :not_found} = Backlog.get_entry(user.id, gone.id)

      view |> element("#missed-#{pick.id} a", "Plan again") |> render_click()
      view |> form("#pick-plan", %{"date" => to_string(soon)}) |> render_submit()

      assert planned(user, pick) == soon
      refute has_element?(view, "#planning-missed")
    end
  end

  describe "dragging" do
    test "onto a day plans the album, onto another one inserts it before", %{conn: conn, user: user, soon: soon} do
      first = ready(user, "First")
      second = ready(user, "Second")
      view = open(conn, soon)

      view |> element("#planning") |> render_hook("plan", %{"id" => to_string(first.id), "date" => to_string(soon)})

      view
      |> element("#planning")
      |> render_hook("plan", %{"id" => to_string(second.id), "date" => to_string(soon), "before" => to_string(first.id)})

      assert [%{name: "Second"}, %{name: "First"}] = Backlog.planned_on(user.id, soon)
      assert has_element?(view, "#{on(soon)} [data-pick='#{first.id}']")
    end

    test "back to the backlog takes it off the month", %{conn: conn, user: user, soon: soon} do
      pick = ready(user, "First", soon)
      view = open(conn, soon)

      view |> element("#planning") |> render_hook("plan", %{"id" => to_string(pick.id), "date" => nil})

      assert planned(user, pick) == nil
      assert has_element?(view, "#planning-ready", "First")
    end

    test "onto the past, or something else than a day, does nothing", %{conn: conn, user: user, today: today} do
      pick = ready(user, "First")
      view = open(conn, today)

      for date <- [to_string(Date.add(today, -1)), "nope"] do
        view |> element("#planning") |> render_hook("plan", %{"id" => to_string(pick.id), "date" => date})
      end

      view |> element("#planning") |> render_hook("plan", %{"id" => "nope", "date" => to_string(today)})

      assert planned(user, pick) == nil
    end
  end

  describe "an album" do
    test "is moved, then goes back to the backlog", %{conn: conn, user: user, soon: soon} do
      pick = ready(user, "First", soon)
      later = Date.add(soon, 1)

      view = open(conn, soon)
      view |> element("#{on(soon)} [data-pick='#{pick.id}']") |> render_click()
      view |> form("#pick-plan", %{"date" => to_string(later)}) |> render_submit()
      assert planned(user, pick) == later

      view = open(conn, later, %{"entry" => pick.id})
      view |> element("#pick-details button", "Cancel") |> render_click()
      assert planned(user, pick) == nil
    end
  end

  test "an album to find opens on those to choose from", %{conn: conn, user: user, soon: soon} do
    pick = add(user, %{artist: "Rosalía", name: "Lux"}, soon)
    {:ok, _} = Backlog.mark_to_find(pick)
    expect(SpotifyApi.Mock, :search_albums, fn "Rosalía Lux" -> {:ok, []} end)

    view = open(conn, soon)
    view |> element("#{on(soon)} .month-item-warning[title*='To find']") |> render_click()
    render_async(view)

    assert has_element?(view, "#pick-match")
  end

  describe "a day" do
    test "takes an album of the backlog", %{conn: conn, user: user, soon: soon} do
      pick = ready(user, "First")

      view = open(conn, soon)
      view |> element("#{on(soon)} a.month-day-link") |> render_click()
      view |> element("#day-picker button", "First") |> render_click()

      assert planned(user, pick) == soon
      refute has_element?(view, "#day-picker")
    end

    test "takes an album from Spotify", %{conn: conn, user: user, soon: soon} do
      found = album_fixture(%{provider_ids: %{spotify: "disco"}, name: "Discovery", artists: [%Artist{name: "Daft Punk"}]})
      expect(SpotifyApi.Mock, :search_albums, fn "discovery" -> {:ok, [Album.put_artist(found)]} end)

      view = open(conn, soon, %{"day" => to_string(soon)})
      view |> element("#day-picker a", "Add an album") |> render_click()
      view |> form("#pick-search") |> render_change(%{"query" => "discovery"})
      render_async(view)
      view |> element("#pick-form button", "Discovery") |> render_click()

      assert [%{album_id: "disco"}] = Backlog.planned_on(user.id, soon)
      assert has_element?(view, "#{on(soon)} [data-pick][title*='Discovery']")
    end

    test "that is over takes nothing", %{conn: conn, today: today} do
      view = open(conn, today, %{"day" => to_string(Date.add(today, -1))})
      refute has_element?(view, "#day-picker")
    end
  end

  test "counts what is planned from today on", %{conn: conn, user: user, today: today, soon: soon} do
    ready(user, "Tonight", today)
    ready(user, "Later", soon)
    ready(user, "Someday")
    ready(user, "Missed", Date.add(today, -1))

    assert has_element?(open(conn, today), "header p", "2 albums planned")
  end

  test "is a click away from the sessions, as the backlog is", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/sessions")

    assert has_element?(view, "header a[href='/sessions/backlog/planning']", "Planning")
    assert has_element?(view, "header a[href='/sessions/backlog']", "Backlog")
  end

  test "leads to the backlog", %{conn: conn, today: today} do
    assert has_element?(open(conn, today), "header a[href='/sessions/backlog']", "Backlog")
  end

  describe "the home page" do
    test "proposes the album of the day", %{conn: conn, user: user, today: today, soon: soon} do
      ready(user, "Later", soon)
      pick = ready(user, "Tonight", today)

      {:ok, view, _html} = live(conn, ~p"/home")
      assert has_element?(view, "#home-ready[href='/sessions/new?entry=#{pick.id}']", "Tonight")
    end

    test "prefers the session that is prepared", %{conn: conn, user: user, today: today} do
      ready(user, "Tonight", today)
      {:ok, album} = Album.create(album_fixture())
      session = session_fixture(%{user_id: user.id, album_id: album.id, status: :preparing})

      {:ok, view, _html} = live(conn, ~p"/home")
      assert has_element?(view, "#home-ready[href*='#{session.share_token}']")
      refute has_element?(view, "#home-ready", "Tonight")
    end
  end
end
