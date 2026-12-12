defmodule PremiereEcouteWeb.Agenda.FeatureFlagTest do
  # Not async: flags are cached globally, so another test enabling :agenda would leak in.
  use PremiereEcouteWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Agenda
  alias PremiereEcouteCore.FeatureFlag

  setup do
    FeatureFlag.disable(:agenda)
    user = user_fixture(%{role: :viewer})

    {:ok, sale} =
      Agenda.create_sale(user, %{
        timezone: "Europe/Paris",
        artists: [%{name: "Daft Punk"}],
        phases: [%{kind: :general, url: "https://a.fr"}]
      })

    {:ok, user: user, sale: sale}
  end

  test "the agenda pages send everyone home while the flag is off", %{conn: conn, user: user, sale: sale} do
    for path <- [~p"/agenda", ~p"/agenda/#{sale.id}"] do
      assert {:error, {:live_redirect, %{to: "/home"}}} = live(conn, path)
    end

    conn = log_in_user(conn, user)

    for path <- [~p"/agenda", ~p"/agenda/#{sale.id}", ~p"/agenda/new", ~p"/agenda/#{sale.id}/edit"] do
      assert {:error, {:live_redirect, %{to: "/home"}}} = live(conn, path)
    end
  end

  test "a streamer's overlay stays empty while the flag is off for them", %{conn: conn, user: user} do
    opened = DateTime.add(DateTime.utc_now(:second), -1, :minute)

    {:ok, _} =
      Agenda.create_sale(user, %{
        timezone: "Europe/Paris",
        artists: [%{name: "Justice"}],
        phases: [%{kind: :general, opens_at: opened, url: "https://a.fr"}]
      })

    {:ok, view, _html} = live(conn, ~p"/agenda/overlay/#{user.username}")
    refute has_element?(view, "#tickets [data-ticket]")

    FeatureFlag.enable(:agenda, for_actor: user)
    {:ok, view, _html} = live(conn, ~p"/agenda/overlay/#{user.username}")
    assert has_element?(view, "#tickets [data-ticket]", "Justice")
  end

  test "the overlay settings offer no agenda overlay while the flag is off", %{conn: conn} do
    streamer = user_fixture(%{role: :streamer})
    {:ok, view, _html} = conn |> log_in_user(streamer) |> live(~p"/users/account/features")

    refute has_element?(view, ~s|#overlay_score_type option[value="agenda"]|)
  end

  test "the overlay settings offer the agenda overlay once the flag is on", %{conn: conn} do
    streamer = user_fixture(%{role: :streamer})
    FeatureFlag.enable(:agenda, for_actor: streamer)
    conn = log_in_user(conn, streamer)

    {:ok, view, _html} = live(conn, ~p"/users/account/features")

    html =
      view
      |> element("form[phx-change='change_overlay_score_type']")
      |> render_change(%{"score_type" => "agenda"})

    assert html =~ "/agenda/overlay/#{streamer.username}"

    # the agenda links here with the overlay already picked
    {:ok, _view, html} = live(conn, ~p"/users/account/features?overlay=agenda")
    assert html =~ "/agenda/overlay/#{streamer.username}"
  end

  test "a user the flag is enabled for reaches the agenda pages", %{conn: conn, user: user, sale: sale} do
    FeatureFlag.enable(:agenda, for_actor: user)

    assert {:error, {:live_redirect, %{to: "/home"}}} = live(conn, ~p"/agenda")

    conn = log_in_user(conn, user)

    for path <- [~p"/agenda", ~p"/agenda/#{sale.id}", ~p"/agenda/new", ~p"/agenda/#{sale.id}/edit"] do
      assert {:ok, _, _} = live(conn, path)
    end
  end
end
