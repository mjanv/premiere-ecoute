defmodule PremiereEcoute.Wrapped.Cards.NextTracks do
  @moduledoc """
  Your best album tracks: the tracks ranked 1 to 5, one per album (see `PremiereEcoute.Wrapped.Card.top_tracks/2` for ties). The first one is the track of the year the last poster names. They play one after the other. Skipped without a rated track.
  """

  @behaviour PremiereEcoute.Wrapped.Card

  alias PremiereEcoute.Wrapped.Card

  @impl true
  def compute(listens) do
    case Card.top_tracks(listens, 5) do
      [first | _] = top ->
        %Card{
          type: :next_tracks,
          data: %{tracks: top},
          appearance: Card.appearance(first.cover_url),
          previews: Enum.flat_map(top, &List.wrap(Card.preview(&1.artist, &1.name)))
        }

      [] ->
        :skip
    end
  end
end
