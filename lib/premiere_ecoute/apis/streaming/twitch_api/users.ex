defmodule PremiereEcoute.Apis.Streaming.TwitchApi.Users do
  @moduledoc """
  Twitch users API.

  Fetches Twitch user profile information from API.
  """

  alias PremiereEcoute.Apis.Streaming.TwitchApi

  @doc """
  Fetches Twitch user profile data.

  Retrieves authenticated user's profile information including ID, login name, display name, email, and broadcaster type.
  """
  @spec get_user_profile(String.t()) :: {:ok, map()} | {:error, term()}
  def get_user_profile(access_token) do
    access_token
    |> TwitchApi.api()
    |> TwitchApi.get(url: "/users")
    |> TwitchApi.handle(200, fn %{"data" => [user | _]} -> user end)
  end

  @doc """
  Fetches the public profile of any Twitch user by id, with the application token.

  Returns `nil` when no user has this id.
  """
  @spec get_user(String.t()) :: {:ok, map() | nil} | {:error, term()}
  def get_user(user_id) do
    TwitchApi.api()
    |> TwitchApi.get(url: "/users", params: [id: user_id])
    |> TwitchApi.handle(200, fn %{"data" => users} -> List.first(users) end)
  end
end
