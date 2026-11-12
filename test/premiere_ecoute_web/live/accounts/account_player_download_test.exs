defmodule PremiereEcouteWeb.Accounts.AccountPlayerDownloadTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import PremiereEcoute.PlayerFixtures

  test "offers the download while no player is enrolled", %{conn: conn} do
    conn = log_in_user(conn, user_fixture())

    {:ok, view, _html} = live(conn, ~p"/users/account")

    assert has_element?(view, "#desktop-player-download[href='/download/player']")
  end

  test "hides the download once a player is enrolled", %{conn: conn} do
    user = user_fixture()
    player_tokens(user)
    conn = log_in_user(conn, user)

    {:ok, view, _html} = live(conn, ~p"/users/account")

    refute has_element?(view, "#desktop-player-download")
  end

  test "offers the download again after the player is disconnected", %{conn: conn} do
    user = user_fixture()
    player_tokens(user)
    conn = log_in_user(conn, user)
    {:ok, view, _html} = live(conn, ~p"/users/account")

    view |> element("#desktop-player button", "Disconnect") |> render_click()

    assert has_element?(view, "#desktop-player-download")
  end
end
