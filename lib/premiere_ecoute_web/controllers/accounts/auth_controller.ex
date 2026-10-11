defmodule PremiereEcouteWeb.Accounts.AuthController do
  @moduledoc """
  OAuth authentication controller for external providers.

  Handles OAuth flows for Twitch and Spotify authentication, managing authorization requests and callbacks, user registration with provider data, terms acceptance for new users, and session management with automatic login.
  """

  use PremiereEcouteWeb, :controller

  require Logger

  alias PremiereEcoute.Accounts.Services.AccountRegistration
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Accounts.User.Consent
  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Apis.Streaming.TwitchApi
  alias PremiereEcouteWeb.Static.Legal
  alias PremiereEcouteWeb.UserAuth

  @doc """
  Initiates OAuth authorization flow for external providers.

  Redirects users to provider authorization page with appropriate scopes based on provider type and role, or shows error if provider credentials are not configured.
  """
  @spec request(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def request(conn, %{"provider" => "twitch", "role" => role} = params) do
    client_id = Application.get_env(:premiere_ecoute, :twitch_client_id)
    redirect_uri = Application.get_env(:premiere_ecoute, :twitch_redirect_uri)

    if client_id && redirect_uri && role in ~w(viewer streamer admin bot) do
      state = 16 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)

      conn
      |> store_return_to(params["return_to"])
      |> put_session(:twitch_oauth_state, state)
      |> redirect(external: TwitchApi.authorization_url(String.to_existing_atom(role), state))
    else
      conn
      |> put_flash(:error, "Twitch login not configured")
      |> redirect(to: ~p"/")
    end
  end

  # Linking Twitch from a page of the app: viewers are asked for the permissions of a viewer,
  # the other roles for those of a streamer
  def request(conn, %{"provider" => "twitch"} = params) do
    role =
      case conn.assigns[:current_scope] do
        %{user: %User{role: role}} when role != :viewer -> "streamer"
        _ -> "viewer"
      end

    request(conn, Map.put(params, "role", role))
  end

  def request(conn, %{"provider" => "spotify"}) do
    client_id = Application.get_env(:premiere_ecoute, :spotify_client_id)
    redirect_uri = Application.get_env(:premiere_ecoute, :spotify_redirect_uri)

    if client_id && redirect_uri do
      case conn.assigns.current_scope do
        %{user: %User{}} ->
          state = 16 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)

          conn
          |> put_session(:spotify_oauth_state, state)
          |> redirect(external: SpotifyApi.authorization_url(nil, state))

        _ ->
          conn
          |> put_flash(:error, "You must be logged in to connect Spotify")
          |> redirect(to: ~p"/")
      end
    else
      conn
      |> put_flash(:error, "Spotify login not configured")
      |> redirect(to: ~p"/")
    end
  end

  @doc """
  Handles OAuth provider callback with authorization code.

  Exchanges authorization code for access tokens, registers or updates user with provider data, creates session, and handles terms acceptance flow for new users.
  """
  @spec callback(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def callback(conn, %{"provider" => "twitch", "code" => code} = params) do
    expected_state = get_session(conn, :twitch_oauth_state)
    conn = delete_session(conn, :twitch_oauth_state)

    if valid_state?(expected_state, params["state"]) do
      twitch_callback(conn, code)
    else
      Logger.warning("Twitch callback rejected: invalid OAuth state")

      conn
      |> put_flash(:error, "Twitch authentication failed")
      |> redirect(to: ~p"/")
    end
  end

  def callback(conn, %{"provider" => "spotify", "code" => code, "state" => state}) do
    expected_state = get_session(conn, :spotify_oauth_state)
    conn = delete_session(conn, :spotify_oauth_state)

    with true <- valid_state?(expected_state, state),
         %{user: %User{id: id}} <- conn.assigns.current_scope,
         {:ok, auth_data} <- SpotifyApi.authorization_code(code, state),
         {:ok, _user} <- AccountRegistration.register_spotify_user(auth_data, id) do
      redirect(conn, to: ~p"/")
    else
      _ ->
        conn
        |> put_flash(:error, "Failed to connect Spotify account")
        |> redirect(to: ~p"/")
    end
  end

  def callback(conn, %{"provider" => provider, "error" => error}) do
    Logger.error("OAuth #{provider} error: #{inspect(error)}")

    conn
    |> put_flash(:info, "#{String.capitalize(provider)} authentication failed")
    |> redirect(to: ~p"/")
  end

  defp valid_state?(expected, received) when is_binary(expected) and is_binary(received),
    do: Plug.Crypto.secure_compare(expected, received)

  defp valid_state?(_, _), do: false

  defp twitch_callback(conn, code) do
    with {:ok, auth_data} <- TwitchApi.authorization_code(code),
         {user, auth_data} when not is_nil(user) <- {User.get_user_by_email(auth_data.email), auth_data},
         {:ok, user} <- AccountRegistration.register_twitch_user(auth_data) do
      conn
      |> put_session(:user_return_to, get_session(conn, :user_return_to) || ~p"/")
      |> UserAuth.log_in_user(user, %{})
    else
      {nil, auth_data} ->
        conn
        |> put_session(:pending_twitch_auth, %{auth_data: auth_data, timestamp: System.system_time(:second)})
        |> redirect(to: ~p"/users/terms-acceptance")

      {:error, reason} ->
        Logger.error("Twitch callback error: #{inspect(reason)}")

        conn
        |> put_flash(:error, "Twitch authentication failed")
        |> redirect(to: ~p"/")
    end
  end

  @doc """
  Completes registration after terms acceptance for new users.

  Validates the acceptance of the terms of use (the privacy and cookies policies only inform, they are not accepted), creates user account with provider data from session, records consent, cleans up temporary session data, and logs user in automatically.
  """
  @spec complete(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def complete(conn, %{} = params) do
    with true <- params["terms"] == "true",
         %{auth_data: auth_data} <- get_session(conn, :pending_twitch_auth),
         {:ok, user} <- AccountRegistration.register_twitch_user(auth_data),
         {:ok, _} <- Consent.accept(user, Legal.document(:terms)) do
      conn
      |> delete_session(:pending_twitch_auth)
      |> put_session(:user_return_to, get_session(conn, :user_return_to) || ~p"/home")
      |> put_flash(:info, "Welcome! Your account has been created successfully.")
      |> UserAuth.log_in_user(user, %{})
    else
      false ->
        conn
        |> put_flash(:error, "All terms must be accepted to complete registration.")
        |> redirect(to: ~p"/")

      {:error, _} ->
        conn
        |> put_flash(:error, "Registration failed. Please try again.")
        |> redirect(to: ~p"/")

      _ ->
        conn
        |> put_flash(:error, "Authentication session expired")
        |> redirect(to: ~p"/")
    end
  end

  # Keeps the page a visitor came from through the login. Only local paths are accepted: anything else would be an open redirect.
  defp store_return_to(conn, "/" <> _ = path) do
    if String.starts_with?(path, "//") or String.contains?(path, ["\\", "\r", "\n"]),
      do: conn,
      else: put_session(conn, :user_return_to, path)
  end

  defp store_return_to(conn, _path), do: conn
end
