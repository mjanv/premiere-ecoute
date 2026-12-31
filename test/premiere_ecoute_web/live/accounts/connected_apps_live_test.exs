defmodule PremiereEcouteWeb.Accounts.ConnectedAppsLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Boruta.Ecto.Admin
  alias PremiereEcoute.Accounts

  setup :register_and_log_in_user

  test "shows a connected application and disconnects it", %{conn: conn, user: user} do
    {:ok, client} = Admin.create_client(%{name: "Claude Connector", redirect_uris: ["https://claude.ai/cb"]})

    {:ok, _token} =
      Boruta.AccessTokensAdapter.create(
        %{client: Boruta.ClientsAdapter.get_client(client.id), sub: to_string(user.id), scope: "mcp"},
        refresh_token: true
      )

    {:ok, view, html} = live(conn, ~p"/users/account")
    assert html =~ "Claude Connector"
    assert html =~ "claude.ai"

    html = view |> element("button[phx-click=disconnect_app]") |> render_click()

    refute html =~ "Claude Connector"
    assert Accounts.list_connected_apps(user) == []
  end
end
