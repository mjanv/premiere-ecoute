defmodule PremiereEcoute.Wrapped.Services.TrackUsage do
  @moduledoc """
  Records how a Wrapped is used, as events: openings and shares on the `wrapped_recap` stream of its viewer, every card shown on the `wrapped_play` stream of whoever watches. `PremiereEcoute.Wrapped.Usage` reads them.
  """

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Events.Store
  alias PremiereEcoute.Events.WrappedCardSeen
  alias PremiereEcoute.Events.WrappedShared
  alias PremiereEcoute.Events.WrappedViewed
  alias PremiereEcoute.Wrapped.Recap

  @doc "Records that a viewer opened their Wrapped, and with which render."
  @spec viewed(Recap.t(), atom() | nil) :: :ok
  def viewed(%Recap{user_id: user_id, year: year}, render \\ nil),
    do: Store.append(%WrappedViewed{id: user_id, year: year, render: name(render)}, stream: "wrapped_recap")

  @doc "Records that a viewer shared their Wrapped, and from which render."
  @spec shared(Recap.t(), atom() | nil) :: :ok
  def shared(%Recap{user_id: user_id, year: year}, render \\ nil),
    do: Store.append(%WrappedShared{id: user_id, year: year, render: name(render)}, stream: "wrapped_recap")

  @doc """
  Records that a card came up on the screen of a user.

  `play` is the UUID the page gave to this play and `index` the place of the card, from 0, in `cards` (their types, in order). Both come from the browser: anything else is ignored. `attrs` takes `kind`, `year`, `render` and `streamer_id`.
  """
  @spec card_seen(User.t(), term(), term(), [String.t() | atom()], map()) :: :ok
  def card_seen(%User{id: id}, play, index, cards, attrs) when is_integer(index) and index >= 0 do
    with {:ok, play} <- Ecto.UUID.cast(play),
         card when not is_nil(card) <- Enum.at(cards, index) do
      %WrappedCardSeen{
        id: id,
        play: play,
        kind: name(attrs.kind),
        year: attrs.year,
        render: name(attrs[:render]),
        card: name(card),
        position: index + 1,
        total: length(cards),
        streamer_id: attrs[:streamer_id]
      }
      |> Store.append(stream: "wrapped_play")
    else
      _ -> :ok
    end
  end

  def card_seen(_user, _play, _index, _cards, _attrs), do: :ok

  defp name(nil), do: nil
  defp name(render), do: to_string(render)
end
