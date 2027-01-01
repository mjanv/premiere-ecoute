defmodule PremiereEcouteWeb.Oauth.RegistrationController do
  @moduledoc """
  OAuth 2.0 Dynamic Client Registration (RFC 7591 / OpenID Connect Dynamic Client Registration 1.0).

  Lets remote MCP clients (e.g. claude.ai custom connectors) register themselves against
  `POST /oauth/register` without a human pre-creating a client, so adding the connector only
  requires the MCP server URL — no manually issued Client ID/Secret.
  """

  use PremiereEcouteWeb, :controller

  alias Boruta.Ecto.Admin
  alias Boruta.Ecto.Client
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Telemetry.McpMetrics

  require Logger

  # Boruta.Openid.register_client/3 both (a) pattern-matches `client_name`/
  # `token_endpoint_auth_method`/`jwks`/`jwks_uri` as ATOM keys to translate them (see
  # parse_registration_params/2 in deps/boruta/lib/boruta/openid.ex), and (b) hands the result to
  # Ecto.Changeset.cast/3, which rejects maps with mixed atom/string keys — so every recognized RFC
  # 7591 key must be atomized up front, not just the translated ones.
  @registration_keys ~w(
    client_name redirect_uris grant_types token_endpoint_auth_method jwks jwks_uri
    id name secret confidential access_token_ttl authorization_code_ttl refresh_token_ttl
    id_token_ttl authorize_scope supported_grant_types token_endpoint_auth_methods
    token_endpoint_jwt_auth_alg jwt_public_key pkce public_refresh_token public_revoke
    id_token_signature_alg id_token_kid userinfo_signed_response_alg logo_uri metadata
  )

  @doc """
  Registers a new OAuth client from the request body and returns its credentials.
  """
  @spec create(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create(conn, registration_params) do
    params = build_registration_params(registration_params)

    if allowed_redirect_uris?(Map.get(params, :redirect_uris, [])) do
      conn = Plug.Conn.put_private(conn, :pkce_required, params[:token_endpoint_auth_method] == "none")
      Boruta.Openid.register_client(conn, drop_none_auth_method(params), __MODULE__)
    else
      McpMetrics.registration(:rejected)

      conn
      |> put_status(:bad_request)
      |> json(%{error: "invalid_redirect_uri", error_description: "Use https, http on localhost or an application scheme."})
    end
  end

  # Anyone can register, and the authorization code goes to the redirect_uri: it must not travel in
  # clear over the network, nor be a uri the browser would execute. Other schemes are how native
  # applications receive their code (RFC 8252).
  @loopback_hosts ["localhost", "127.0.0.1", "::1"]
  @unsafe_schemes ["javascript", "data", "file", "vbscript", "about", "blob"]

  defp allowed_redirect_uris?(uris) when is_list(uris), do: Enum.all?(uris, &allowed_redirect_uri?/1)
  defp allowed_redirect_uris?(_uris), do: false

  defp allowed_redirect_uri?(uri) when is_binary(uri) do
    case URI.new(uri) do
      {:ok, %URI{scheme: "http", host: host}} -> host in @loopback_hosts
      {:ok, %URI{scheme: scheme}} -> scheme not in @unsafe_schemes
      {:error, _} -> false
    end
  end

  defp allowed_redirect_uri?(_uri), do: false

  defp build_registration_params(params) do
    params
    |> Map.take(@registration_keys)
    |> Map.new(fn {key, value} -> {String.to_existing_atom(key), value} end)
    |> rename_grant_types()
  end

  # RFC 7591's wire field is `grant_types`; Boruta.Ecto.Client's schema field is
  # `supported_grant_types` — Boruta.Openid only translates client_name/token_endpoint_auth_method/
  # jwks/jwks_uri, not this one, so it must be renamed here or the value is silently dropped by cast/3.
  defp rename_grant_types(%{grant_types: grant_types} = params) do
    params
    |> Map.delete(:grant_types)
    |> Map.put(:supported_grant_types, grant_types)
  end

  defp rename_grant_types(params), do: params

  # "none" (RFC 7591 §2 — no client authentication, e.g. PKCE public clients) is not a
  # member of Boruta.Ecto.Client's token_endpoint_auth_methods enum (basic/post/jwt variants only),
  # so it would fail registration_changeset's validate_subset. Drop it here; pkce gets granted
  # in client_registered/2 via a trusted post-create admin patch instead (see there for why).
  defp drop_none_auth_method(%{token_endpoint_auth_method: "none"} = params) do
    Map.delete(params, :token_endpoint_auth_method)
  end

  defp drop_none_auth_method(params), do: params

  @doc """
  Responds with the registered client.
  """
  @spec client_registered(Plug.Conn.t(), term()) :: Plug.Conn.t()
  def client_registered(conn, client) do
    client = grant(conn, client)
    McpMetrics.registration(:registered)

    conn
    |> put_status(:created)
    |> json(%{
      client_id: client.id,
      client_secret: client.secret,
      client_secret_expires_at: 0,
      client_id_issued_at: System.system_time(:second),
      client_name: client.name,
      redirect_uris: client.redirect_uris,
      grant_types: client.supported_grant_types,
      token_endpoint_auth_method: auth_method(conn, client)
    })
  end

  # RFC 7591 wants a single string where Boruta stores a list: claude.ai refuses the registration
  # when it gets the list.
  defp auth_method(%Plug.Conn{private: %{pkce_required: true}}, _client), do: "none"
  defp auth_method(_conn, client), do: List.first(client.token_endpoint_auth_methods)

  # Boruta >= 2.3.7 fixed CVE-2026-65635 (over-privileged self-registered OAuth clients) by no
  # longer letting POST /oauth/register callers cast :pkce/:confidential/:supported_grant_types
  # (registration_changeset only casts a safe attribute subset — see @registration_attributes in
  # deps/boruta/lib/boruta/adapters/ecto/schemas/client.ex). The grants are therefore decided here,
  # right after creation, through Admin.update_client/2 (the trusted path) and never from
  # caller-supplied params. Every client gets the authorization code and refresh token grants only:
  # Boruta's default also includes client_credentials, which would issue tokens without a user.
  # `client` is a Boruta.Oauth.Client, so the Boruta.Ecto.Client is re-fetched by id first.
  defp grant(conn, client) do
    attrs = Map.merge(%{supported_grant_types: ["authorization_code", "refresh_token"]}, public_client_attrs(conn))

    case Repo.get(Client, client.id) do
      nil ->
        client

      stored ->
        {:ok, updated} = stored |> Repo.preload(:authorized_scopes) |> Admin.update_client(attrs)
        updated
    end
  end

  # "none"-auth clients (claude.ai for instance) have no secret: they need PKCE to get a token, and
  # the right to refresh it without authenticating, or their users sign in again every day.
  defp public_client_attrs(%Plug.Conn{private: %{pkce_required: true}}), do: %{pkce: true, public_refresh_token: true}
  defp public_client_attrs(_conn), do: %{}

  @doc """
  Responds with the validation errors of a failed registration.
  """
  @spec registration_failure(Plug.Conn.t(), Ecto.Changeset.t()) :: Plug.Conn.t()
  def registration_failure(conn, changeset) do
    McpMetrics.registration(:rejected)
    Logger.warning("OAuth dynamic client registration failed: #{inspect(changeset.errors)}")

    conn
    |> put_status(:bad_request)
    |> json(%{error: "invalid_client_metadata", error_description: "Client registration parameters are invalid."})
  end
end
