defmodule PremiereEcouteWeb.Oauth.AuthorizeController do
  @moduledoc """
  OAuth 2.1 authorize endpoint with a consent screen.

  `GET /oauth/authorize` validates the request (client, redirect_uri, scope, PKCE) via
  `Boruta.Oauth.preauthorize/3` and shows a consent screen. Approving it issues a `POST` back to
  this same path, which calls `Boruta.Oauth.authorize/3` to mint the authorization code and
  redirect to the client's `redirect_uri`. Denying redirects back with `error=access_denied`.
  """

  @behaviour Boruta.Oauth.AuthorizeApplication

  use PremiereEcouteWeb, :controller

  alias Boruta.Oauth.AuthorizationSuccess
  alias Boruta.Oauth.AuthorizeResponse
  alias Boruta.Oauth.Client
  alias Boruta.Oauth.Error
  alias Boruta.Oauth.ResourceOwner
  alias PremiereEcoute.Telemetry.McpMetrics
  alias PremiereEcouteWeb.Oauth.AuthorizeHTML

  # The consent decision is only read from a POST body (CSRF-protected), never from the query
  # string: a GET link carrying `approved=true` must not mint a code without user interaction.
  @doc """
  Authorizes the client once the user approved the consent, otherwise renders the consent page.
  """
  @spec authorize(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def authorize(%Plug.Conn{method: "POST", body_params: %{"approved" => "true"}} = conn, _params) do
    conn
    |> Boruta.Oauth.authorize(resource_owner(conn), __MODULE__)
  end

  def authorize(%Plug.Conn{method: "POST", body_params: %{"approved" => "false"}} = conn, _params) do
    deny(conn)
  end

  def authorize(%Plug.Conn{} = conn, _params) do
    conn
    |> Boruta.Oauth.preauthorize(resource_owner(conn), __MODULE__)
  end

  @impl Boruta.Oauth.AuthorizeApplication
  def preauthorize_success(conn, %AuthorizationSuccess{client: client, redirect_uri: redirect_uri}) do
    conn
    |> put_view(AuthorizeHTML)
    |> render(:consent, client: client, destination: destination(redirect_uri), query_string: conn.query_string)
  end

  @impl Boruta.Oauth.AuthorizeApplication
  def preauthorize_error(conn, %Error{} = error), do: render_error(conn, error)

  @impl Boruta.Oauth.AuthorizeApplication
  def authorize_success(conn, %AuthorizeResponse{} = response) do
    McpMetrics.authorization(:approved)
    redirect(conn, external: AuthorizeResponse.redirect_to_url(response))
  end

  @impl Boruta.Oauth.AuthorizeApplication
  def authorize_error(conn, %Error{format: format} = error) when not is_nil(format) do
    redirect(conn, external: Error.redirect_to_url(error))
  end

  def authorize_error(conn, %Error{} = error), do: render_error(conn, error)

  # The part of the redirect_uri that says who receives the authorization code. An application
  # scheme is shown with its host, which alone could pass for a website.
  defp destination(redirect_uri) do
    case URI.parse(redirect_uri) do
      %URI{scheme: scheme, host: host} when scheme in ["http", "https"] -> host
      %URI{scheme: scheme, host: host} -> "#{scheme}://#{host}"
    end
  end

  defp resource_owner(%Plug.Conn{assigns: %{current_scope: %{user: user}}}) do
    %ResourceOwner{sub: to_string(user.id), username: user.email}
  end

  # The redirect_uri comes from the query string, so it is only trusted once it matches one of the
  # redirect_uris registered for the client (same check Boruta applies on approval).
  defp deny(%Plug.Conn{query_params: %{"client_id" => client_id, "redirect_uri" => redirect_uri} = params} = conn)
       when is_binary(client_id) and is_binary(redirect_uri) do
    with %Client{} = client <- Boruta.ClientsAdapter.get_client(client_id),
         :ok <- Client.check_redirect_uri(client, redirect_uri) do
      McpMetrics.authorization(:denied)
      redirect(conn, external: denied_url(redirect_uri, params["state"]))
    else
      _ -> invalid_redirect(conn)
    end
  end

  defp deny(conn), do: invalid_redirect(conn)

  defp denied_url(redirect_uri, state) do
    query =
      [error: "access_denied", error_description: "The resource owner denied the request"]
      |> Kernel.++(if is_binary(state), do: [state: state], else: [])
      |> URI.encode_query()

    separator = if String.contains?(redirect_uri, "?"), do: "&", else: "?"
    redirect_uri <> separator <> query
  end

  defp invalid_redirect(conn) do
    render_error(conn, %Error{
      status: :bad_request,
      error: :invalid_request,
      error_description: "Invalid client or redirect_uri."
    })
  end

  defp render_error(conn, %Error{status: status, error: error, error_description: error_description}) do
    conn
    |> put_status(status)
    |> put_view(AuthorizeHTML)
    |> render(:error, error: error, error_description: error_description)
  end
end
