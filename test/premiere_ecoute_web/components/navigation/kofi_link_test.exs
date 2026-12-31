defmodule PremiereEcouteWeb.Components.Navigation.KofiLinkTest do
  use PremiereEcouteWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  setup do
    previous = Application.get_env(:premiere_ecoute, :kofi_username)
    Application.put_env(:premiere_ecoute, :kofi_username, "someone")
    on_exit(fn -> Application.put_env(:premiere_ecoute, :kofi_username, previous) end)
  end

  test "is in the header of /home, unless no username is configured", %{conn: conn} do
    conn = log_in_user(conn, user_fixture())
    {:ok, view, _} = live(conn, ~p"/home")
    assert has_element?(view, ~s(#kofi-link[href="https://ko-fi.com/someone"]))
    Application.put_env(:premiere_ecoute, :kofi_username, nil)
    {:ok, view, _} = live(conn, ~p"/home")
    refute has_element?(view, "#kofi-link")
  end
end
