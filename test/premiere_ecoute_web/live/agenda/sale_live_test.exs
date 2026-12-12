defmodule PremiereEcouteWeb.Agenda.SaleLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Agenda

  setup do
    PremiereEcouteCore.FeatureFlag.enable(:agenda)
    creator = user_fixture(%{role: :viewer})

    {:ok, sale} =
      Agenda.create_sale(creator, %{
        timezone: "Europe/Paris",
        artists: [%{name: "Daft Punk"}, %{name: "Kavinsky"}],
        shows: [
          %{date: ~D[2030-06-12], venue: "Stade de France", city: "Saint-Denis", country: "FR"},
          %{date: ~D[2030-06-14], venue: "Groupama Stadium", city: "Lyon", country: "FR"}
        ],
        phases: [
          %{
            kind: :general,
            opens_at: ~U[2030-01-12 09:00:00Z],
            url: "https://www.ticketmaster.fr/general",
            notes: "Max 4 tickets"
          },
          %{kind: :presale, label: "Orange presale", opens_at: ~U[2030-01-10 09:00:00Z], url: "https://www.fnacspectacles.com/x"}
        ]
      })

    {:ok, creator: creator, sale: sale}
  end

  test "shows phases in order with their buy links, every show, and who added it", %{conn: conn, creator: creator, sale: sale} do
    {:ok, view, html} = live(conn, ~p"/agenda/#{sale.id}")

    assert html =~ "Daft Punk"
    assert html =~ "Kavinsky"
    assert html =~ "Max 4 tickets"
    assert html =~ "Groupama Stadium"
    assert html =~ creator.username

    [first, second] = view |> render() |> Floki.parse_document!() |> Floki.find("#phases [data-phase]")
    assert Floki.text(first) =~ "Orange presale"
    assert Floki.text(second) =~ "General sale"

    assert has_element?(view, ~s|a[href="https://www.fnacspectacles.com/x"][target="_blank"]|, "Fnac Spectacles")
  end

  test "the calendar links each opening to its sale", %{conn: conn, sale: sale} do
    {:ok, view, _html} = live(conn, ~p"/agenda?month=2030-01")

    assert has_element?(view, ~s|#day-2030-01-10 a[href="/agenda/#{sale.id}"]|)
  end

  test "an anonymous visitor is sent to log in to bookmark", %{conn: conn, sale: sale} do
    {:ok, view, _html} = live(conn, ~p"/agenda/#{sale.id}")

    assert has_element?(view, ~s|a[href="/agenda/#{sale.id}/sign-in"]|, "Bookmark")

    conn = get(conn, ~p"/agenda/#{sale.id}/sign-in")
    assert get_session(conn, :user_return_to) == "/agenda/#{sale.id}/sign-in"
  end

  test "a logged-in visitor bookmarks and unbookmarks the sale", %{conn: conn, sale: sale} do
    viewer = user_fixture(%{role: :viewer})
    {:ok, view, _html} = conn |> log_in_user(viewer) |> live(~p"/agenda/#{sale.id}")

    view |> element("#bookmark") |> render_click()
    assert Agenda.bookmarked?(viewer, sale)
    assert view |> element("#bookmark") |> render() =~ "Bookmarked"

    view |> element("#bookmark") |> render_click()
    refute Agenda.bookmarked?(viewer, sale)
  end

  test "only the creator sees the creator actions and history", %{conn: conn, creator: creator, sale: sale} do
    {:ok, view, _html} = conn |> log_in_user(user_fixture(%{role: :viewer})) |> live(~p"/agenda/#{sale.id}")
    refute has_element?(view, "#creator-actions")
    refute has_element?(view, "#history")

    {:ok, view, _html} = build_conn() |> log_in_user(creator) |> live(~p"/agenda/#{sale.id}")
    assert has_element?(view, "#creator-actions")
    assert view |> element("#history") |> render() =~ "Created"
  end

  test "the creator cancels the sale and reverts it from the history", %{conn: conn, creator: creator, sale: sale} do
    {:ok, view, _html} = conn |> log_in_user(creator) |> live(~p"/agenda/#{sale.id}")

    view |> element("#cancel-sale") |> render_click()
    assert Enum.all?(Agenda.get_sale(sale.id).phases, &(&1.status == :cancelled))
    assert view |> element("#history") |> render() =~ "Edited"

    view |> element("#revert") |> render_click()
    assert Agenda.get_sale(sale.id).phases == sale.phases
    assert view |> element("#history") |> render() =~ "Reverted"
  end

  test "the creator deletes the sale and restores it", %{conn: conn, creator: creator, sale: sale} do
    {:ok, view, _html} = conn |> log_in_user(creator) |> live(~p"/agenda/#{sale.id}")

    view |> element("#delete-sale") |> render_click()
    assert Agenda.get_sale(sale.id) == nil
    assert has_element?(view, "#deleted-banner")

    view |> element("#restore") |> render_click()
    assert Agenda.get_sale(sale.id)
    refute has_element?(view, "#deleted-banner")
  end

  test "a missing or deleted sale sends others back to the agenda", %{conn: conn, creator: creator, sale: sale} do
    {:ok, _} = Agenda.delete_sale(creator, sale)

    assert {:error, {:live_redirect, %{to: "/agenda"}}} = live(conn, ~p"/agenda/#{sale.id}")
    assert {:error, {:live_redirect, %{to: "/agenda"}}} = live(conn, ~p"/agenda/not-an-id")
  end

  test "the creator finds the edit link", %{conn: conn, creator: creator, sale: sale} do
    {:ok, view, _html} = conn |> log_in_user(creator) |> live(~p"/agenda/#{sale.id}")

    assert has_element?(view, ~s|#creator-actions a[href="/agenda/#{sale.id}/edit"]|, "Edit")
  end

  test "dates carry their year", %{conn: conn, sale: sale} do
    {:ok, view, _html} = live(conn, ~p"/agenda/#{sale.id}")

    [presale, _general] = view |> render() |> Floki.parse_document!() |> Floki.find("#phases [data-phase]")
    assert Floki.text(presale) =~ "Jan 2030"
    assert Floki.text(presale) =~ "Thu 10 Jan 2030, 10:00"
    assert view |> element("#shows") |> render() =~ "Wed 12 Jun 2030"
  end
end
