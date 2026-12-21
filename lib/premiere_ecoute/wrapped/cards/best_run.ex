defmodule PremiereEcoute.Wrapped.Cards.BestRun do
  @moduledoc """
  Best run: the viewer's best-rated stretch of 5 consecutive tracks on an album (`PremiereEcoute.Wrapped.Run`), or of 3 when no stretch of 5 is worth a card.

  Its tracks play one after the other, as on the album. Shown only when it stands out from how the viewer votes: its average is at least 1 point above the viewer's average over all their tracks, and the viewer does not give every track about the same score (their scores spread by at least 0.5). A run says nothing otherwise.
  """

  @behaviour PremiereEcoute.Wrapped.Card

  alias PremiereEcoute.Wrapped.Card
  alias PremiereEcoute.Wrapped.Listen
  alias PremiereEcoute.Wrapped.Run

  # Tracks in a run, the longest first: five say more about an album, three still give the card to the
  # viewers who rarely vote on five tracks in a row (at least 337 of 1 363 viewers in 2026, against 199 with five alone)
  @lengths [5, 3]
  # Points above the viewer's own average for a run to be worth a card
  @lift 1.0
  # Below this spread of all their track scores, a viewer votes the same everywhere
  @flat 0.5

  @impl true
  def compute(listens) do
    tracks = listens |> Listen.tracks() |> Enum.filter(& &1.result.score)
    {mean, spread} = tracks |> Enum.map(& &1.result.score) |> Run.stats()

    with true <- spread >= @flat,
         {listen, run} <- Enum.find_value(@lengths, &worth(best(tracks, &1), mean)) do
      %Card{
        type: :best_run,
        data: %{
          album: %{name: listen.entity.album.name, artist: Listen.artist(listen), cover_url: Listen.cover_url(listen)},
          tracks: Enum.map(run.tracks, &Map.take(&1, [:number, :name, :score])),
          average: run.average
        },
        appearance: Card.appearance(listen),
        previews: Enum.flat_map(run.tracks, &List.wrap(Card.preview(Listen.artist(listen), &1.name)))
      }
    else
      _ -> :skip
    end
  end

  # A run worth a card stands out from the viewer's average
  defp worth({_listen, run} = best, mean) when run.average - mean >= @lift, do: best
  defp worth(_best, _mean), do: nil

  # The best run of `length` tracks of each album, then the best of them; ties go to the most recent vote
  defp best(tracks, length) do
    tracks
    |> Enum.group_by(& &1.entity.album_id)
    |> Enum.flat_map(fn {_album_id, listens} ->
      scored = Enum.map(listens, &%{number: &1.entity.track_number, name: &1.entity.name, score: &1.result.score, listen: &1})

      case Run.best(scored, length) do
        nil -> []
        run -> [{hd(run.tracks).listen, run}]
      end
    end)
    |> Enum.max_by(fn {_listen, run} -> {Run.rank(run), run.average, latest(run)} end, fn -> nil end)
  end

  defp latest(run), do: run.tracks |> Enum.map(&DateTime.to_unix(&1.listen.result.voted_at)) |> Enum.max()
end
