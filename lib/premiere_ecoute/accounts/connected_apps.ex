defmodule PremiereEcoute.Accounts.ConnectedApps do
  @moduledoc """
  The applications a user granted access to their account through OAuth, and how to take it back.

  Tokens are revoked through the Boruta adapters, one by one: they also drop them from its cache,
  where a token updated in the database alone would stay valid.
  """

  import Ecto.Query

  alias Boruta.Ecto.Client
  alias Boruta.Ecto.Token
  alias Boruta.Oauth
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Telemetry.McpMetrics

  @type app :: %{id: String.t(), name: String.t() | nil, redirect_uris: [String.t()], connected_at: DateTime.t()}

  @doc """
  Lists the applications holding a usable access or refresh token of the user, oldest first.
  """
  @spec list(User.t()) :: [app()]
  def list(%User{} = user) do
    now = System.os_time(:second)
    refreshable_since = DateTime.add(DateTime.utc_now(), -Boruta.Config.refresh_token_max_ttl(), :second)

    Token
    |> where([t], t.sub == ^to_string(user.id) and t.type == "access_token" and is_nil(t.revoked_at))
    |> where(
      [t],
      t.expires_at > ^now or
        (not is_nil(t.refresh_token) and is_nil(t.refresh_token_revoked_at) and t.inserted_at > ^refreshable_since)
    )
    |> join(:inner, [t], c in Client, on: c.id == t.client_id)
    |> group_by([_t, c], c.id)
    |> order_by([t], asc: min(t.inserted_at))
    |> select([t, c], %{id: c.id, name: c.name, redirect_uris: c.redirect_uris, connected_at: min(t.inserted_at)})
    |> Repo.all()
  end

  @doc """
  Revokes every token and pending authorization code the application holds for the user.
  """
  @spec disconnect(User.t(), String.t()) :: :ok
  def disconnect(%User{} = user, client_id) do
    Token
    |> where([t], t.sub == ^to_string(user.id) and t.client_id == ^client_id and is_nil(t.revoked_at))
    |> Repo.all()
    |> case do
      [] ->
        :ok

      tokens ->
        Enum.each(tokens, &revoke/1)
        McpMetrics.disconnection()
    end
  end

  defp revoke(%Token{type: "code"} = token) do
    {:ok, _} = Boruta.CodesAdapter.revoke(%Oauth.Token{type: "code", value: token.value})
  end

  defp revoke(%Token{} = token) do
    oauth_token = %Oauth.Token{type: "access_token", client: %Oauth.Client{id: token.client_id}, value: token.value}

    {:ok, _} = Boruta.AccessTokensAdapter.revoke_refresh_token(oauth_token)
    {:ok, _} = Boruta.AccessTokensAdapter.revoke(oauth_token)
  end
end
