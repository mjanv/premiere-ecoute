defmodule PremiereEcoute.Wrapped.Run do
  @moduledoc """
  Best run: the best-rated stretch of consecutive tracks of an album, 3 by default.

  A run is ranked by its average minus half the spread of its scores (population standard deviation): an even stretch beats a stretch with the same average and one weak track, and a flat but middling one does not reach the top. Settings chosen on the 2026 production votes, see `docs/plans/WRAPPED_BEST_RUN.md`.
  """

  # Weight of the spread in the rank of a run
  @spread 0.5

  @typedoc "A scored track of one album or session."
  @type track :: %{
          required(:number) => integer(),
          required(:name) => String.t(),
          required(:score) => float(),
          optional(atom()) => any()
        }

  @type t :: %{tracks: [track()], average: float(), spread: float()}

  @doc """
  The best run of `length` tracks among the scored tracks of one album or session, or `nil` without `length` consecutive tracks.

  Tracks are consecutive when their numbers follow each other: a track without score breaks the stretch. Ties go to the higher average, then to the earlier run on the album.
  """
  @spec best([track()], pos_integer()) :: t() | nil
  def best(tracks, length \\ 3) do
    tracks
    |> Enum.sort_by(& &1.number)
    |> Enum.chunk_every(length, 1, :discard)
    |> Enum.filter(&consecutive?(&1, length))
    |> Enum.map(&run/1)
    |> Enum.sort_by(&{rank(&1), &1.average}, :desc)
    |> List.first()
  end

  @doc "Rank of a run: its average minus half its spread."
  @spec rank(t()) :: float()
  def rank(%{average: average, spread: spread}), do: average - @spread * spread

  @doc "Mean and population standard deviation of scores; `{0.0, 0.0}` without any."
  @spec stats([number()]) :: {float(), float()}
  def stats([]), do: {0.0, 0.0}

  def stats(scores) do
    mean = Enum.sum(scores) / Kernel.length(scores)
    variance = Enum.sum(Enum.map(scores, &((&1 - mean) ** 2))) / Kernel.length(scores)

    {mean, :math.sqrt(variance)}
  end

  defp consecutive?([first | _] = window, length), do: List.last(window).number - first.number == length - 1

  defp run(window) do
    {average, spread} = window |> Enum.map(& &1.score) |> stats()

    %{tracks: window, average: average, spread: spread}
  end
end
