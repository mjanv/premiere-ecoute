defmodule PremiereEcoute.Awards.Services.Tally do
  @moduledoc """
  Ranks the nominees of an award from the ballots.

  Borda count over the `top_n` slots: a nominee ranked first gets `top_n` points, second `top_n - 1`, and so on. Ties are broken by the number of first places, then by the number of ballots naming the nominee. Nominees named on no ballot are left out.
  """

  alias PremiereEcoute.Awards.Award
  alias PremiereEcoute.Awards.Ballot
  alias PremiereEcoute.Awards.Nominee

  @type row :: %{
          rank: pos_integer(),
          nominee: Nominee.t(),
          points: non_neg_integer(),
          first_places: non_neg_integer(),
          mentions: non_neg_integer()
        }

  @doc "Returns the ranked results of an award and the number of ballots."
  @spec results(Award.t()) :: %{ballots: non_neg_integer(), rows: [row()]}
  def results(%Award{} = award) do
    ballots = Ballot.picks(award)
    %{ballots: length(ballots), rows: rank(award, ballots)}
  end

  @doc "Ranks the nominees of an award from a list of ballots picks (nominee ids, best first)."
  @spec rank(Award.t(), [[integer()]]) :: [row()]
  def rank(%Award{nominees: nominees, top_n: top_n}, ballots) do
    nominees = Map.new(nominees, &{&1.id, &1})

    ballots
    |> Enum.flat_map(&Enum.with_index(&1, 1))
    |> Enum.filter(fn {id, _position} -> Map.has_key?(nominees, id) end)
    |> Enum.group_by(fn {id, _} -> id end, fn {_, position} -> position end)
    |> Enum.map(fn {id, positions} ->
      %{
        nominee: nominees[id],
        points: positions |> Enum.map(&max(top_n - &1 + 1, 0)) |> Enum.sum(),
        first_places: Enum.count(positions, &(&1 == 1)),
        mentions: length(positions)
      }
    end)
    |> Enum.sort_by(&{&1.points, &1.first_places, &1.mentions}, :desc)
    |> Enum.with_index(1)
    |> Enum.map(fn {row, rank} -> Map.put(row, :rank, rank) end)
  end
end
