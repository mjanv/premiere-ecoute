defmodule PremiereEcouteWeb.Agenda.OverlayLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Agenda

  defp sale!(user, artist, phases) do
    {:ok, sale} = Agenda.create_sale(user, %{timezone: "Europe/Paris", artists: [%{name: artist}], phases: phases})
    sale
  end

  defp ago(minutes), do: DateTime.add(DateTime.utc_now(:second), -minutes, :minute)

  setup do
    PremiereEcouteCore.FeatureFlag.enable(:agenda)
    {:ok, streamer: user_fixture(%{role: :streamer})}
  end

  test "lists every sale of the month still upcoming or open, bookmarked or not", %{conn: conn, streamer: streamer} do
    today = Date.utc_today()
    next_month = today |> Date.end_of_month() |> Date.add(1)

    open = sale!(streamer, "Daft Punk", [%{kind: :general, opens_at: ago(1), url: "https://a.fr"}])

    sale!(streamer, "Justice", [
      %{kind: :presale, opens_at: DateTime.new!(Date.end_of_month(today), ~T[20:00:00]), url: "https://a.fr"}
    ])

    sale!(streamer, "Air", [%{kind: :general, opens_at: ago(3), closes_at: ago(2), url: "https://a.fr"}])
    sale!(streamer, "Gorillaz", [%{kind: :general, opens_at: DateTime.new!(next_month, ~T[12:00:00]), url: "https://a.fr"}])
    Agenda.bookmark(streamer, open)

    {:ok, view, _html} = live(conn, ~p"/agenda/overlay/#{streamer.username}")

    tickets = view |> render() |> Floki.parse_document!() |> Floki.find("#tickets [data-ticket]") |> Enum.map(&Floki.text/1)
    assert [daft_punk, justice] = tickets
    assert daft_punk =~ "Daft Punk"
    assert justice =~ "Justice"
    refute has_element?(view, "#tickets .agenda-stub--bookmarked")
  end

  test "picks up new sales on its next refresh", %{conn: conn, streamer: streamer} do
    {:ok, view, _html} = live(conn, ~p"/agenda/overlay/#{streamer.username}")
    refute has_element?(view, "#tickets [data-ticket]")

    sale!(user_fixture(), "Phoenix", [%{kind: :general, opens_at: ago(1), url: "https://a.fr"}])
    send(view.pid, :refresh)

    assert has_element?(view, "#tickets [data-ticket]", "Phoenix")
  end

  test "sends an unknown streamer away like the other overlays", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/"}}} = live(conn, ~p"/agenda/overlay/nobody")
  end
end
