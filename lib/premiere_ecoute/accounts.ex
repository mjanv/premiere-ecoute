defmodule PremiereEcoute.Accounts do
  @moduledoc """
  The Accounts context.
  """

  use PremiereEcouteCore.Context

  alias PremiereEcoute.Accounts.ConnectedApps
  alias PremiereEcoute.Accounts.Services
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Accounts.User.Follow
  alias PremiereEcoute.Accounts.User.OauthToken
  alias PremiereEcoute.Accounts.User.Profile
  alias PremiereEcoute.Accounts.User.Token

  ## Applications connected through OAuth
  defdelegate list_connected_apps(user), to: ConnectedApps, as: :list
  defdelegate disconnect_app(user, client_id), to: ConnectedApps, as: :disconnect

  ## User
  defdelegate preload_user(user), to: User, as: :preload
  defdelegate get_user_by_email(email), to: User
  defdelegate get_user_by_email_and_password(email, password), to: User
  defdelegate get_user_by_twitch_id(twitch_user_id), to: User
  defdelegate get_user_by_username(username), to: User
  defdelegate get_user!(id), to: User, as: :get
  defdelegate sudo_mode?(user, minutes \\ -20), to: User
  defdelegate create_user(attrs), to: User, as: :create
  defdelegate update_user_email(user, token), to: User
  defdelegate change_user_password(user, attrs \\ %{}, opts \\ []), to: User, as: :password_changeset
  defdelegate update_user_password(user, attrs), to: User
  defdelegate update_user_role(user, role), to: User
  defdelegate download_associated_data(scope), to: Services.AccountCompliance
  defdelegate delete_account(scope), to: Services.AccountCompliance

  @doc "Returns the list of admins."
  @spec admins() :: list(User.t())
  def admins, do: User.all(where: [role: :admin])

  @doc "Returns the list of bots."
  @spec bots() :: list(User.t())
  def bots, do: User.all(where: [role: :bot])

  @doc "Returns the list of streamers."
  @spec streamers() :: list(User.t())
  def streamers, do: User.all(where: [role: :streamer])

  defdelegate page_members(page, page_size), to: User

  ## User Profile
  defdelegate profile(user, path, default \\ nil), to: Profile, as: :get
  defdelegate edit_user_profile(user, attrs), to: User

  ## User Token
  defdelegate generate_user_api_token(user, name \\ nil), to: Token
  defdelegate get_user_by_api_token(token), to: Token
  defdelegate list_user_api_tokens(user), to: Token
  defdelegate delete_user_api_token(user, token_id), to: Token
  defdelegate delete_user_api_tokens(user), to: Token
  defdelegate generate_user_session_token(user), to: Token
  defdelegate get_user_by_session_token(token), to: Token
  defdelegate get_user_by_magic_link_token(token), to: Token
  defdelegate login_user_by_magic_link(token), to: Token
  defdelegate deliver_user_update_email_instructions(user, email, fun), to: Token
  defdelegate deliver_login_instructions(user, fun), to: Token
  defdelegate delete_user_session_token(token), to: Token

  ## Oauth Token
  defdelegate delete_all_oauth_tokens(user), to: OauthToken, as: :delete_all_tokens

  ## Follow
  defdelegate follow(follower, followed), to: Follow
  defdelegate unfollow(follower, followed), to: Follow
  defdelegate following?(follower_id, followed_id), to: Follow
  defdelegate follower_count(user_id), to: Follow
  defdelegate following_list(user_id), to: Follow
  defdelegate discover_follows(user), to: Follow
  defdelegate follow_streamer(scope, streamer), to: Services.AccountFollow
  defdelegate follow_streamers(scope), to: Services.AccountFollow
  defdelegate maybe_renew_token(scope, provider), to: Services.TokenRenewal
end
