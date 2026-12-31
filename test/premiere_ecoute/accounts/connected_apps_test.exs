defmodule PremiereEcoute.Accounts.ConnectedAppsTest do
  use PremiereEcoute.DataCase, async: true

  import PremiereEcoute.AccountsFixtures

  alias Boruta.Ecto.Admin
  alias Boruta.Oauth.Authorization.AccessToken
  alias PremiereEcoute.Accounts

  defp app(name) do
    {:ok, client} = Admin.create_client(%{name: name, redirect_uris: ["https://claude.ai/cb"]})
    client
  end

  defp token(client, user) do
    {:ok, token} =
      Boruta.AccessTokensAdapter.create(
        %{client: Boruta.ClientsAdapter.get_client(client.id), sub: to_string(user.id), scope: "mcp"},
        refresh_token: true
      )

    token
  end

  test "lists each application of the user once" do
    [user, other] = [user_fixture(), user_fixture()]
    claude = app("Claude")
    for _ <- 1..2, do: token(claude, user)
    token(app("Other"), other)

    assert [%{id: id, name: "Claude", redirect_uris: ["https://claude.ai/cb"]}] = Accounts.list_connected_apps(user)
    assert id == claude.id
  end

  test "disconnecting revokes the tokens of this user for this application only" do
    [user, other] = [user_fixture(), user_fixture()]
    [claude, cursor] = [app("Claude"), app("Cursor")]
    revoked = token(claude, user)
    kept = [token(cursor, user), token(claude, other)]

    assert {:ok, _} = AccessToken.authorize(value: revoked.value)
    assert Accounts.disconnect_app(user, claude.id) == :ok

    assert {:error, _} = AccessToken.authorize(value: revoked.value)
    assert {:error, _} = AccessToken.authorize(refresh_token: revoked.refresh_token)
    for token <- kept, do: assert({:ok, _} = AccessToken.authorize(value: token.value))
    assert [%{name: "Cursor"}] = Accounts.list_connected_apps(user)
  end
end
