defmodule PremiereEcoute.Wrapped.Services.ResolveRooms do
  @moduledoc """
  Completes the your rooms card with what the listens of a viewer do not tell: how many sessions the streamer ran during the year, the share of them the viewer attended, and the Twitch avatar of the streamer.

  The card is kept whatever fails: `total` and `share` are `nil` for an unknown streamer, `avatar_url` is `nil` when Twitch has no picture or does not answer.
  """

  require Logger

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Apis
  alias PremiereEcoute.Sessions
  alias PremiereEcoute.Wrapped.Card

  @doc "Completes the your rooms card among the cards of a year, and leaves the others alone."
  @spec resolve([Card.t()], integer()) :: [Card.t()]
  def resolve(cards, year), do: Enum.map(cards, &card(&1, year))

  defp card(%Card{type: :your_rooms, data: %{streamer: streamer}} = card, year) do
    user = Accounts.get_user_by_username(streamer.name)
    total = user && Sessions.count_sessions_by_year(user, year)

    put_in(
      card.data.streamer,
      Map.merge(streamer, %{total: total, share: share(streamer.sessions, total), avatar_url: avatar(user)})
    )
  end

  defp card(card, _year), do: card

  defp share(_sessions, total) when total in [nil, 0], do: nil
  defp share(sessions, total), do: min(round(sessions / total * 100), 100)

  @doc "The Twitch profile picture of a user, or `nil` without one or when Twitch does not answer."
  @spec avatar(User.t() | nil) :: String.t() | nil
  # The avatar is a nice-to-have: a failing lookup must never take the recap down with it
  def avatar(%User{twitch: %{user_id: twitch_id}}) when is_binary(twitch_id) do
    case Apis.twitch().get_user(twitch_id) do
      {:ok, %{"profile_image_url" => url}} when url != "" ->
        url

      {:ok, _} ->
        nil

      {:error, reason} ->
        Logger.warning("Cannot fetch Twitch avatar of #{twitch_id}: #{inspect(reason)}")
        nil
    end
  end

  def avatar(_user), do: nil
end
