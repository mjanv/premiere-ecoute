defmodule PremiereEcoute.Apis.Streaming.TwitchApi do
  @moduledoc """
  # Twitch API Client

  Central client for Twitch API integration providing authentication, chat messaging, event subscriptions, and poll management functionality. This module acts as the main interface for all Twitch-related operations, delegating to specialized submodules for specific API domains while handling common concerns like authentication, request configuration, and telemetry.

  ## Accounts

  Handles OAuth2 authorization flow with Twitch, including generating authorization URLs, exchanging authorization codes for access tokens, and refreshing expired tokens. Manages both user and application access tokens with automatic token retrieval and caching.

  ## Chat

  Provides chat messaging capabilities for Twitch channels, including sending regular messages and announcements with color formatting. Messages are sent on behalf of authenticated users with appropriate channel permissions.

  ## EventSub

  Manages Twitch EventSub subscriptions for real-time event notifications. Supports subscribing to various event types, managing active subscriptions, and canceling subscriptions when no longer needed.

  ## Polls

  Facilitates Twitch poll creation and management, allowing broadcasters to create interactive polls, retrieve poll status, and end active polls. Polls enable audience engagement through voting mechanisms.
  """

  use PremiereEcouteCore.Api, api: :twitch

  alias PremiereEcoute.Accounts.Scope
  alias PremiereEcoute.Twitch.Redemption
  alias PremiereEcoute.Twitch.Reward

  defmodule Behaviour do
    @moduledoc "Twitch API Behaviour"

    alias PremiereEcoute.Accounts.Scope
    alias PremiereEcoute.Accounts.User
    alias PremiereEcoute.Apis.Streaming.TwitchApi.Rewards
    alias PremiereEcoute.Twitch.Marker
    alias PremiereEcoute.Twitch.Redemption
    alias PremiereEcoute.Twitch.Reward
    alias PremiereEcoute.Twitch.Video

    # Accounts
    @callback client_credentials() :: {:ok, map()} | {:error, any()}
    @callback authorization_url(scope :: String.t() | nil, state :: String.t() | nil) :: String.t()
    @callback authorization_code(code :: String.t()) :: {:ok, map()} | {:error, any()}
    @callback renew_token(refresh_token :: String.t()) :: {:ok, map()} | {:error, any()}

    # Chat
    @callback send_chat_message(scope :: Scope.t(), message :: String.t()) :: :ok
    @callback send_reply_message(scope :: Scope.t(), message :: String.t(), reply_to :: String.t()) :: :ok
    @callback send_chat_announcement(scope :: Scope.t(), message :: String.t(), color :: String.t()) :: :ok

    # EventSub
    @callback get_event_subscriptions(scope :: Scope.t()) :: {:ok, [map()]} | {:error, term()}
    @callback subscribe(scope :: Scope.t(), type :: String.t()) :: {:ok, map()} | {:error, term()}
    @callback unsubscribe(scope :: Scope.t(), type :: String.t()) :: {:ok, String.t()} | {:error, term()}
    @callback resubscribe(scope :: Scope.t(), type :: String.t()) :: {:ok, map()} | {:error, term()}
    @callback cancel_all_subscriptions(scope :: Scope.t()) :: {:ok, [String.t()]} | {:error, term()}

    # Polls
    @callback create_poll(scope :: Scope.t(), poll :: map()) :: {:ok, map()} | {:error, term()}
    @callback end_poll(scope :: Scope.t(), poll_id :: String.t()) :: {:ok, map()} | {:error, term()}
    @callback get_poll(scope :: Scope.t(), poll_id :: String.t()) :: {:ok, map()} | {:error, term()}

    # Rewards
    @callback create_reward(scope :: Scope.t(), attrs :: Rewards.create_attrs()) ::
                {:ok, Reward.t()} | {:error, term()}
    @callback get_rewards(scope :: Scope.t()) :: {:ok, [Reward.t()]} | {:error, term()}
    @callback update_reward(scope :: Scope.t(), reward_id :: Reward.id(), attrs :: Rewards.update_attrs()) ::
                {:ok, Reward.t()} | {:error, term()}
    @callback delete_reward(scope :: Scope.t(), reward_id :: Reward.id()) ::
                :ok | {:error, term()}
    @callback get_redemptions(
                scope :: Scope.t(),
                reward_id :: Reward.id(),
                status :: Redemption.status()
              ) :: {:ok, [Redemption.t()]} | {:error, term()}
    @callback update_redemption_status(
                scope :: Scope.t(),
                reward_id :: Reward.id(),
                redemption_id :: Redemption.id(),
                status :: Redemption.status()
              ) :: {:ok, Redemption.t()} | {:error, term()}

    # Markers
    @callback create_marker(scope :: Scope.t(), description :: String.t() | nil) ::
                {:ok, Marker.t()} | {:error, term()}
    @callback get_markers(scope :: Scope.t(), opts :: [video_id: String.t()]) ::
                {:ok, [Marker.t()]} | {:error, term()}

    # Videos
    @callback get_video(scope :: Scope.t(), video_id :: Video.id()) :: {:ok, Video.t()} | {:error, term()}
    @callback get_videos(scope :: Scope.t(), opts :: keyword()) :: {:ok, [Video.t()]} | {:error, term()}

    # Channels
    @callback get_followed_channels(scope :: Scope.t()) :: {:ok, [map()]} | {:error, term()}
    @callback get_followed_channel(scope :: Scope.t(), user :: User.t()) :: {:ok, map() | nil} | {:error, term()}

    # Users
    @callback get_user_profile(access_token :: String.t()) :: {:ok, map()} | {:error, term()}
    @callback get_user(user_id :: String.t()) :: {:ok, map() | nil} | {:error, term()}
  end

  @doc """
  Creates Twitch API request client with application credentials.

  Configures request client with application access token for server-to-server API calls without user context.
  """
  @spec api :: Req.Request.t()
  def api do
    [
      base_url: url(:api),
      headers: [
        {"Client-Id", Application.get_env(:premiere_ecoute, :twitch_client_id)},
        {"Authorization", "Bearer #{token(nil)}"},
        {"Content-Type", "application/json"}
      ]
    ]
    |> new()
  end

  @doc """
  Creates Twitch API request client with user or token authentication.

  Configures request client with user access token from scope or provided token string for authenticated API calls.
  """
  @spec api(Scope.t() | binary()) :: Req.Request.t()
  def api(%Scope{user: %{twitch: %{access_token: access_token}}}) do
    [
      base_url: url(:api),
      headers: [
        {"Client-Id", Application.get_env(:premiere_ecoute, :twitch_client_id)},
        {"Authorization", "Bearer #{access_token}"},
        {"Content-Type", "application/json"}
      ]
    ]
    |> new()
  end

  def api(token) when is_binary(token) do
    [
      base_url: url(:api),
      headers: [
        {"Client-Id", Application.get_env(:premiere_ecoute, :twitch_client_id)},
        {"Authorization", "Bearer #{token(token)}"},
        {"Content-Type", "application/json"}
      ]
    ]
    |> new()
  end

  @doc """
  Creates Twitch OAuth2 accounts request client.

  Configures request client for OAuth2 token operations with client credentials automatically injected into request body.
  """
  @spec accounts :: Req.Request.t()
  def accounts do
    id = Application.get_env(:premiere_ecoute, :twitch_client_id)
    secret = Application.get_env(:premiere_ecoute, :twitch_client_secret)

    [
      base_url: url(:accounts),
      headers: [{"Content-Type", "application/x-www-form-urlencoded"}]
    ]
    |> new()
    |> Req.Request.append_request_steps(
      body: fn request ->
        body = Map.merge(%{client_id: id, client_secret: secret}, request.body)
        %{request | body: URI.encode_query(body)}
      end
    )
  end

  # Accounts
  defdelegate client_credentials, to: __MODULE__.Accounts
  defdelegate authorization_url(scope \\ nil, state \\ nil), to: __MODULE__.Accounts
  defdelegate authorization_code(code), to: __MODULE__.Accounts
  defdelegate renew_token(refresh_token), to: __MODULE__.Accounts

  # Chat
  defdelegate send_chat_message(scope, message), to: __MODULE__.Chat
  defdelegate send_reply_message(scope, message, reply_to), to: __MODULE__.Chat
  defdelegate send_chat_announcement(scope, type, color), to: __MODULE__.Chat

  # EventSub
  defdelegate get_event_subscriptions(scope), to: __MODULE__.EventSub
  defdelegate subscribe(scope, type), to: __MODULE__.EventSub
  defdelegate unsubscribe(scope, type), to: __MODULE__.EventSub
  defdelegate resubscribe(scope, type), to: __MODULE__.EventSub
  defdelegate cancel_all_subscriptions(scope), to: __MODULE__.EventSub

  # Polls
  defdelegate create_poll(scope, poll), to: __MODULE__.Polls
  defdelegate end_poll(scope, poll_id), to: __MODULE__.Polls
  defdelegate get_poll(scope, poll_id), to: __MODULE__.Polls

  # Channels
  defdelegate get_followed_channels(scope), to: __MODULE__.Channels
  defdelegate get_followed_channel(scope, user), to: __MODULE__.Channels

  # Users
  defdelegate get_user_profile(access_token), to: __MODULE__.Users
  defdelegate get_user(user_id), to: __MODULE__.Users

  # Rewards
  defdelegate create_reward(scope, attrs), to: __MODULE__.Rewards
  defdelegate get_rewards(scope), to: __MODULE__.Rewards
  defdelegate update_reward(scope, reward_id, attrs), to: __MODULE__.Rewards
  defdelegate delete_reward(scope, reward_id), to: __MODULE__.Rewards
  defdelegate get_redemptions(scope, reward_id, status), to: __MODULE__.Rewards
  defdelegate update_redemption_status(scope, reward_id, redemption_id, status), to: __MODULE__.Rewards

  # Markers
  defdelegate create_marker(scope, description \\ nil), to: __MODULE__.Markers
  defdelegate get_markers(scope, opts \\ []), to: __MODULE__.Markers

  # Videos
  defdelegate get_video(scope, video_id), to: __MODULE__.Videos
  defdelegate get_videos(scope, opts \\ []), to: __MODULE__.Videos
end
