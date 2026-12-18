defmodule PremiereEcoute.Wrapped.Cards.NextSingles do
  @moduledoc """
  Next singles: the singles ranked 2 to 5 by the viewer's own score, after the single of the year. Skipped with fewer than two of them.
  """

  @behaviour PremiereEcoute.Wrapped.Card

  alias PremiereEcoute.Wrapped.Card
  alias PremiereEcoute.Wrapped.Listen

  @impl true
  def compute(listens) do
    case listens |> Listen.singles() |> Card.top(5) do
      [_, second, _ | _] = top ->
        %Card{
          type: :next_singles,
          data: %{singles: top |> tl() |> Enum.map(&Card.scored/1)},
          appearance: Card.appearance(second),
          preview: Card.preview(second)
        }

      _ ->
        :skip
    end
  end
end
