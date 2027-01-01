defmodule PremiereEcouteWeb.Sessions.PublicPlanningLiveTest do
  use PremiereEcouteWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Sessions.Backlog

  setup %{conn: conn} do
    user = user_fixture(%{role: :streamer})
    PremiereEcouteCore.FeatureFlag.enable(:backlog, for_actor: user)
    {:ok, conn: conn, user: user, today: Date.utc_today(), path: "/sessions/#{user.username}/planning"}
  end

  defp publish(user), do: {:ok, _user} = Backlog.publish_planning(user, true)

  defp plan(user, attrs, date) do
    {:ok, pick} = Backlog.add_entry(user.id, attrs)
    {:ok, pick} = Backlog.plan_entry(user.id, pick.id, date)
    pick
  end

  defp album(name), do: %{album_id: "id-#{name}", name: name, artist: "Daft Punk"}

  describe "the page" do
    test "shows the planning to anyone, without anything to change it", %{conn: conn, user: user, today: today, path: path} do
      publish(user)
      pick = plan(user, album("Discovery"), today)

      {:ok, view, _html} = live(conn, path)

      assert has_element?(view, "#planning-month [data-day='#{today}'] [title*='Discovery']")
      assert has_element?(view, "#upcoming-#{pick.id}", "Discovery")
      refute has_element?(view, "#planning-month a")
      refute has_element?(view, "[draggable=true]")
      refute has_element?(view, "[data-pick]")
    end

    test "keeps to the streamer the viewer names and the notes of the planning", %{
      conn: conn,
      user: user,
      today: today,
      path: path
    } do
      publish(user)
      {:ok, pick} = Backlog.add_viewer_entry(user.id, album("Discovery"), "secret_viewer")
      {:ok, _} = Backlog.plan_entry(user.id, pick.id, today)
      plan(user, %{artist: "Rosalía", name: "Lux", release: to_string(Date.add(today, 5))}, today)

      {:ok, _view, html} = live(conn, path)

      assert html =~ "Lux"
      refute html =~ "secret_viewer"
      refute html =~ "Planned before its release"
    end

    test "moves from month to month", %{conn: conn, user: user, today: today, path: path} do
      publish(user)
      next = today |> Date.end_of_month() |> Date.add(1)
      plan(user, album("Next month"), next)

      {:ok, view, _html} = live(conn, path)
      view |> element("button[phx-value-direction=next]") |> render_click()

      assert_patch(view, "#{path}?month=#{Calendar.strftime(next, "%Y-%m")}")
      assert has_element?(view, "#planning-month [data-day='#{next}'] [title*='Next month']")
    end

    test "links to the calendar", %{conn: conn, user: user, path: path} do
      publish(user)
      {:ok, view, _html} = live(conn, path)

      assert has_element?(view, "a[href^='webcal://'][href$='#{path}.ics']")
      assert has_element?(view, "a[href^='https://calendar.google.com/'][href*='webcal%3A%2F%2F']")
    end

    test "follows the changes, and closes when it is no longer public", %{conn: conn, user: user, today: today, path: path} do
      publish(user)
      {:ok, view, _html} = live(conn, path)

      plan(user, album("Just added"), today)
      assert render(view) =~ "Just added"

      {:ok, _user} = user.id |> Accounts.get_user!() |> Backlog.publish_planning(false)
      assert_redirect(view, "/")
    end

    test "does not tell a private planning from an unknown streamer", %{conn: conn, path: path} do
      assert {:error, {:redirect, %{to: "/", flash: flash}}} = live(conn, path)
      assert {:error, {:redirect, %{to: "/", flash: ^flash}}} = live(conn, "/sessions/nobody/planning")
    end

    test "does not take the address of the planning of the streamer", %{conn: conn, user: user} do
      {:ok, view, _html} = conn |> log_in_user(user) |> live("/sessions/backlog/planning")
      assert has_element?(view, "#planning-month a.month-day-link")
    end
  end

  describe "the calendar" do
    test "is served to the calendar apps", %{conn: conn, user: user, today: today, path: path} do
      publish(user)
      plan(user, album("Discovery"), today)

      conn = conn |> put_req_header("accept", "text/calendar") |> get(path <> ".ics")

      assert conn |> get_resp_header("content-type") |> hd() =~ "text/calendar"
      assert response(conn, 200) =~ "DTSTART;VALUE=DATE:#{Calendar.strftime(today, "%Y%m%d")}"
      assert conn.resp_body =~ "SUMMARY:Daft Punk - Discovery"
    end

    test "is not found when it is private, or of nobody", %{conn: conn, path: path} do
      assert conn |> get(path <> ".ics") |> response(404)
      assert conn |> get("/sessions/nobody/planning.ics") |> response(404)
    end
  end

  describe "sharing it from the planning" do
    test "is off at first, then gives both links", %{conn: conn, user: user, path: path} do
      {:ok, view, _html} = conn |> log_in_user(user) |> live("/sessions/backlog/planning")

      view |> element("header a[href*='share']") |> render_click()
      refute has_element?(view, "#public-planning-url")

      view |> element("#share-planning button[role=switch][aria-checked=false]") |> render_click()
      assert has_element?(view, "#public-planning-url", path)
      assert has_element?(view, "#public-calendar-url", path <> ".ics")
      assert Backlog.planning_public?(Accounts.get_user!(user.id))

      view |> element("#share-planning button[role=switch][aria-checked=true]") |> render_click()
      refute has_element?(view, "#public-planning-url")
      refute Backlog.planning_public?(Accounts.get_user!(user.id))
    end
  end
end
