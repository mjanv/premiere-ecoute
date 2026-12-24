defmodule PremiereEcouteWeb.Agenda.AgendaLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Agenda

  defp sale!(user, artist, phases, shows \\ [%{date: ~D[2030-06-01], venue: "Zénith", city: "Paris"}]) do
    {:ok, sale} =
      Agenda.create_sale(user, %{timezone: "Europe/Paris", artists: [%{name: artist}], shows: shows, phases: phases})

    sale
  end

  setup do
    PremiereEcouteCore.FeatureFlag.enable(:agenda)
    {:ok, user: user_fixture(%{role: :viewer})}
  end

  test "places each phase opening on its day, in the viewer's zone", %{conn: conn, user: user} do
    sale!(user, "Daft Punk", [
      %{kind: :presale, opens_at: ~U[2030-03-14 09:00:00Z], url: "https://www.ticketmaster.fr/a"},
      %{kind: :general, opens_at: ~U[2030-03-16 23:30:00Z], url: "https://www.ticketmaster.fr/b"}
    ])

    {:ok, view, _html} = live(conn, ~p"/agenda?month=2030-03")

    presale = view |> element("#day-2030-03-14") |> render()
    assert presale =~ "Daft Punk"
    assert presale =~ "Presale"
    assert presale =~ "10:00"

    # 23:30 UTC is already the next day in Paris
    assert view |> element("#day-2030-03-17") |> render() =~ "General sale"
    refute view |> element("#day-2030-03-16") |> render() =~ "Daft Punk"
  end

  test "moves between months", %{conn: conn, user: user} do
    sale!(user, "Justice", [%{kind: :general, opens_at: ~U[2030-04-02 09:00:00Z], url: "https://a.fr"}])

    {:ok, view, _html} = live(conn, ~p"/agenda?month=2030-03")
    assert render(view) =~ "March"

    view |> element("a[aria-label='Next month']") |> render_click()

    assert_patch(view, ~p"/agenda?month=2030-04")
    assert view |> element("#day-2030-04-02") |> render() =~ "Justice"
  end

  test "lists phases without a date apart from the grid", %{conn: conn, user: user} do
    sale!(user, "Radiohead", [%{kind: :general, url: "https://www.seetickets.com/x"}])

    {:ok, view, _html} = live(conn, ~p"/agenda?month=2030-03")

    assert view |> element("#announced") |> render() =~ "Radiohead"
  end

  test "only a logged-in visitor is offered to add a sale", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/agenda")
    refute has_element?(view, ~s|a[href="/agenda/new"]|)

    {:ok, view, _html} = conn |> log_in_user(user) |> live(~p"/agenda")
    assert has_element?(view, ~s|a[href="/agenda/new"]|, "Add a sale")
  end

  test "opens the sale form without reloading the page", %{conn: conn, user: user} do
    {:ok, view, _html} = conn |> log_in_user(user) |> live(~p"/agenda")

    assert {:ok, form, _html} = live_redirect(view, to: ~p"/agenda/new")
    assert has_element?(form, "#sale-form")
  end

  test "sends a visitor who is not logged in to log in from the sale form", %{conn: conn} do
    conn = get(conn, ~p"/agenda/new")

    assert redirected_to(conn) == ~p"/"
    assert get_session(conn, :user_return_to) == "/agenda/new"
  end

  test "points streamers to the agenda overlay for their stream", %{conn: conn, user: viewer} do
    {:ok, view, _html} = conn |> log_in_user(viewer) |> live(~p"/agenda")
    refute has_element?(view, "#stream-overlay")

    {:ok, view, _html} = conn |> log_in_user(user_fixture(%{role: :streamer})) |> live(~p"/agenda")
    assert has_element?(view, ~s|#stream-overlay[href="/users/account/features?overlay=agenda"]|)
  end

  test "shows only the weeks the month touches", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/agenda?month=2030-03")

    assert has_element?(view, "#day-2030-02-25")
    assert has_element?(view, "#day-2030-03-31")
    refute has_element?(view, "#day-2030-04-01")
  end

  test "highlights the openings of the sales the visitor bookmarked", %{conn: conn, user: user} do
    bookmarked = sale!(user, "Daft Punk", [%{kind: :presale, opens_at: ~U[2030-03-14 09:00:00Z], url: "https://a.fr"}])
    sale!(user, "Justice", [%{kind: :general, opens_at: ~U[2030-03-14 12:00:00Z], url: "https://a.fr"}])
    Agenda.bookmark(user, bookmarked)

    {:ok, view, _html} = conn |> log_in_user(user) |> live(~p"/agenda?month=2030-03")

    assert has_element?(view, "#day-2030-03-14 .agenda-stub--bookmarked", "Daft Punk")
    refute has_element?(view, "#day-2030-03-14 .agenda-stub--bookmarked", "Justice")
  end

  test "beside the grid, a logged-in visitor sees their bookmarked openings of the month", %{conn: conn, user: user} do
    daft_punk =
      sale!(user, "Daft Punk", [
        %{kind: :presale, opens_at: ~U[2030-03-14 09:00:00Z], url: "https://a.fr"},
        %{kind: :general, opens_at: ~U[2030-04-02 09:00:00Z], url: "https://a.fr"}
      ])

    justice = sale!(user, "Justice", [%{kind: :general, opens_at: ~U[2030-03-02 09:00:00Z], url: "https://a.fr"}])
    sale!(user, "Kavinsky", [%{kind: :general, opens_at: ~U[2030-03-20 09:00:00Z], url: "https://a.fr"}])
    # drawn on the grid, which starts on Monday 25 February, but not part of March
    air = sale!(user, "Air", [%{kind: :general, opens_at: ~U[2030-02-26 09:00:00Z], url: "https://a.fr"}])
    for sale <- [daft_punk, justice, air], do: Agenda.bookmark(user, sale)

    {:ok, view, _html} = live(conn, ~p"/agenda?month=2030-03")
    refute has_element?(view, "#bookmarks")

    {:ok, view, _html} = conn |> log_in_user(user) |> live(~p"/agenda?month=2030-03")
    assert view |> element("#day-2030-03-20") |> render() =~ "Kavinsky"

    [first, second] = view |> render() |> Floki.parse_document!() |> Floki.find("#bookmarks [data-day]")
    assert Floki.text(first) =~ "Justice"
    assert Floki.text(second) =~ "Daft Punk"
    refute view |> element("#bookmarks") |> render() =~ "Kavinsky"
    refute view |> element("#bookmarks") |> render() =~ "Air"
  end

  test "a grid cell names the headliner and counts the other artists", %{conn: conn, user: user} do
    {:ok, _} =
      Agenda.create_sale(user, %{
        timezone: "Europe/Paris",
        artists: [%{name: "Daft Punk"}, %{name: "Kavinsky"}, %{name: "Justice"}],
        phases: [%{kind: :general, opens_at: ~U[2030-03-14 09:00:00Z], url: "https://a.fr"}]
      })

    {:ok, view, _html} = live(conn, ~p"/agenda?month=2030-03")

    assert has_element?(view, "#day-2030-03-14 .agenda-stub__artist", "Daft Punk")
    assert has_element?(view, "#day-2030-03-14 .agenda-stub__artist", "+2")
    refute has_element?(view, "#day-2030-03-14 .agenda-stub__artist", "Kavinsky")
  end
end
