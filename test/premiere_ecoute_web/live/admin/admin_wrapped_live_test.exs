defmodule PremiereEcouteWeb.Admin.AdminWrappedLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Wrapped

  @year Date.utc_today().year

  test "shows how the Wrappeds are played, card by card", %{conn: conn} do
    viewer = user_fixture()
    play = Ecto.UUID.generate()
    for i <- 0..1, do: Wrapped.card_seen(viewer, play, i, ~w(year_in_music top_album recap), %{kind: :viewer, year: @year})

    {:ok, view, _html} = conn |> log_in_user(user_fixture(%{role: :admin})) |> live(~p"/admin/wrapped")

    assert has_element?(view, "#usage-cards", "year_in_music")
    assert has_element?(view, "#play-#{play}", viewer.username)
    assert has_element?(view, "#play-#{play}", "top_album (2/3)")
  end
end
