defmodule PremiereEcouteWeb.Agenda.OverlayLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Agenda

  # The zone of the overlay when the browser gives none: its month is not the UTC one around midnight.
  @zone "Europe/Paris"

  defp sale!(user, artist, phases) do
    {:ok, sale} = Agenda.create_sale(user, %{timezone: "Europe/Paris", artists: [%{name: artist}], phases: phases})
    sale
  end

  defp at(date, time), do: DateTime.new!(date, time, @zone, Tzdata.TimeZoneDatabase)

  defp today, do: DateTime.utc_now() |> DateTime.shift_zone!(@zone, Tzdata.TimeZoneDatabase) |> DateTime.to_date()

  # Never before the current month, which would leave the sale out in its first minutes.
  defp ago(minutes) do
    month_start = at(Date.beginning_of_month(today()), ~T[00:00:00])
    Enum.max([DateTime.add(DateTime.utc_now(:second), -minutes, :minute), month_start], DateTime)
  end

  setup do
    PremiereEcouteCore.FeatureFlag.enable(:agenda)
    {:ok, streamer: user_fixture(%{role: :streamer})}
  end

  test "lists every sale of the month still upcoming or open, bookmarked or not", %{conn: conn, streamer: streamer} do
    end_of_month = Date.end_of_month(today())
    next_month = Date.add(end_of_month, 1)

    open = sale!(streamer, "Daft Punk", [%{kind: :general, opens_at: ago(1), url: "https://a.fr"}])

    sale!(streamer, "Justice", [
      %{kind: :presale, opens_at: at(end_of_month, ~T[23:59:00]), url: "https://a.fr"}
    ])

    sale!(streamer, "Air", [%{kind: :general, opens_at: ago(3), closes_at: ago(2), url: "https://a.fr"}])
    sale!(streamer, "Gorillaz", [%{kind: :general, opens_at: at(next_month, ~T[12:00:00]), url: "https://a.fr"}])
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
