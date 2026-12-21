defmodule PremiereEcoute.Wrapped.Cards.NextAlbums do
  @moduledoc """
  Next albums: the albums ranked 2 to 5 by the viewer's own score. Their first tracks play one after the other. Skipped with fewer than two of them.
  """

  @behaviour PremiereEcoute.Wrapped.Card

  alias PremiereEcoute.Wrapped.Card
  alias PremiereEcoute.Wrapped.Listen

  @impl true
  def compute(listens) do
    case listens |> Listen.albums() |> Card.top(5) do
      [_, second, _ | _] = [_ | next] ->
        %Card{
          type: :next_albums,
          data: %{albums: Enum.map(next, &Card.scored/1)},
          appearance: Card.appearance(second),
          previews: Enum.flat_map(next, &List.wrap(Card.preview(&1)))
        }

      _ ->
        :skip
    end
  end
end
