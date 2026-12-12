defmodule PremiereEcouteWeb.Agenda.SaleFormLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Agenda
  alias PremiereEcoute.Discography.Artist

  setup %{conn: conn} do
    PremiereEcouteCore.FeatureFlag.enable(:agenda)
    user = user_fixture(%{role: :viewer})
    {:ok, user: user, conn: log_in_user(conn, user)}
  end

  defp fill(view, params), do: view |> form("#sale-form", sale: params) |> render_change()

  test "an anonymous visitor cannot add a sale" do
    assert {:error, {:redirect, _}} = live(build_conn(), ~p"/agenda/new")
  end

  test "adds a sale, reading phase times in the chosen zone", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/agenda/new")
    view |> element("#add-show") |> render_click()

    fill(view, %{
      timezone: "Europe/Paris",
      artists: %{"0" => %{name: "Daft Punk"}},
      shows: %{"0" => %{date: "2030-06-12", venue: "Stade de France", city: "Saint-Denis", country: "FR"}},
      phases: %{"0" => %{kind: "presale", opens_at_local: "2030-01-10T10:00", url: "https://www.ticketmaster.fr/x"}}
    })

    assert render(view) =~ "Ticketmaster"

    {:ok, _view, html} = view |> form("#sale-form") |> render_submit() |> follow_redirect(conn)

    assert html =~ "Daft Punk"
    assert [sale] = Agenda.list_sales(%{}, ~U[2030-01-01 00:00:00Z])
    assert sale.user_id == user.id
    assert [%{opens_at: ~U[2030-01-10 09:00:00Z], status: :scheduled}] = sale.phases
  end

  test "shows errors and saves nothing while invalid", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/agenda/new")

    fill(view, %{artists: %{"0" => %{name: "Daft Punk"}}, phases: %{"0" => %{kind: "general", url: "ftp://nope"}}})
    html = view |> form("#sale-form") |> render_submit()

    assert html =~ "must be an http(s) link"
    assert Agenda.list_sales(%{state: :announced}) == []
  end

  test "adds and removes rows", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/agenda/new")
    count = fn -> view |> render() |> Floki.parse_document!() |> Floki.find("[data-phase-row]") |> length() end

    assert count.() == 1
    view |> element("#add-phase") |> render_click()
    assert count.() == 2
    view |> element("#remove-phases-1") |> render_click()
    assert count.() == 1
  end

  test "adding or removing a row does not flag fields nobody filled in yet", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/agenda/new")

    view |> element("#add-phase") |> render_click()
    refute render(view) =~ "can&#39;t be blank"

    view |> element("#remove-phases-1") |> render_click()
    view |> element("#add-artist") |> render_click()
    refute render(view) =~ "can&#39;t be blank"
  end

  test "links an artist picked from the discography", %{conn: conn} do
    {:ok, artist} = Artist.create_if_not_exists(%{name: "Daft Punk"})
    {:ok, view, _html} = live(conn, ~p"/agenda/new")

    fill(view, %{artists: %{"0" => %{name: "daft"}}})
    view |> element("#artist-suggestions-0 button", "Daft Punk") |> render_click()

    fill(view, %{timezone: "Europe/Paris", phases: %{"0" => %{kind: "general", url: "https://a.fr"}}})
    view |> form("#sale-form") |> render_submit()

    assert [%{artists: [%{name: "Daft Punk", artist_id: artist_id}]}] = Agenda.list_sales(%{state: :announced})
    assert artist_id == artist.id
  end

  describe "edit" do
    setup %{user: user} do
      {:ok, sale} =
        Agenda.create_sale(user, %{
          timezone: "Europe/Paris",
          artists: [%{name: "Daft Punk"}],
          phases: [%{kind: :general, url: "https://a.fr", opens_at: ~U[2030-01-12 09:00:00Z]}]
        })

      {:ok, sale: sale}
    end

    test "the creator edits the sale from a prefilled form", %{conn: conn, sale: sale} do
      {:ok, view, html} = live(conn, ~p"/agenda/#{sale.id}/edit")
      assert html =~ "2030-01-12T10:00"

      fill(view, %{phases: %{"0" => %{opens_at_local: "2030-01-12T11:00"}}})
      {:ok, _view, _html} = view |> form("#sale-form") |> render_submit() |> follow_redirect(conn)

      assert [%{opens_at: ~U[2030-01-12 10:00:00Z]}] = Agenda.get_sale(sale.id).phases
    end

    test "anyone else is sent back to the sale", %{sale: sale} do
      conn = log_in_user(build_conn(), user_fixture(%{role: :viewer}))

      assert {:error, {:live_redirect, %{to: to}}} = live(conn, ~p"/agenda/#{sale.id}/edit")
      assert to == "/agenda/#{sale.id}"
    end
  end
end
