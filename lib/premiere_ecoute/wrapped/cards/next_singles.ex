defmodule PremiereEcoute.Wrapped.Cards.NextSingles do
  @moduledoc """
  Next singles: the singles ranked 2 to 5 by the viewer's own score, after the single of the year. They play one after the other. Skipped with fewer than two of them.
  """

  @behaviour PremiereEcoute.Wrapped.Card

  alias PremiereEcoute.Wrapped.Card
  alias PremiereEcoute.Wrapped.Listen

  @impl true
  def compute(listens) do
    case listens |> Listen.singles() |> Card.top(5) do
      [_, second, _ | _] = [_ | next] ->
        %Card{
          type: :next_singles,
          data: %{singles: Enum.map(next, &Card.scored/1)},
          appearance: Card.appearance(second),
          previews: Enum.flat_map(next, &List.wrap(Card.preview(&1)))
        }

      _ ->
        :skip
    end
  end
end
