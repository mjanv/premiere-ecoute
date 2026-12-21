defmodule PremiereEcoute.Wrapped.Cards.YourRooms do
  @moduledoc """
  Your rooms: the streamer the viewer listened with the most, and how many of their sessions the viewer was in.

  Sessions are counted from the albums and singles: a rated track is heard in the session of its album. A tie goes to the first name. Skipped below two sessions with the same streamer. The sessions the streamer ran during the year, the share the viewer attended and the avatar are added by `PremiereEcoute.Wrapped.Services.ResolveRooms`.
  """

  @behaviour PremiereEcoute.Wrapped.Card

  alias PremiereEcoute.Wrapped.Card
  alias PremiereEcoute.Wrapped.Listen

  @min_sessions 2

  @impl true
  def compute(listens) do
    heard = Listen.albums(listens) ++ Listen.singles(listens)

    case heard |> Enum.flat_map(& &1.result.streamers) |> Enum.frequencies() |> Enum.min_by(&rank/1, fn -> nil end) do
      {name, sessions} when sessions >= @min_sessions ->
        latest = List.last(Listen.albums(listens)) || Enum.max_by(heard, &DateTime.to_unix(&1.result.voted_at))

        %Card{
          type: :your_rooms,
          data: %{streamer: %{name: name, sessions: sessions}},
          appearance: Card.appearance(latest),
          previews: List.wrap(Card.preview(latest))
        }

      _ ->
        :skip
    end
  end

  defp rank({name, sessions}), do: {-sessions, name}
end
