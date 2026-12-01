defmodule PremiereEcoute.Awards.Services.CastBallot do
  @moduledoc """
  Records the ranked top of a viewer.

  The picks must be distinct nominees of the award, at most `top_n` of them, and the award must accept ballots. A new ballot replaces the previous one of the viewer. The streamer dashboard is notified on `"award:<id>"`.
  """

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Awards.Award
  alias PremiereEcoute.Awards.Ballot

  @doc "Creates or replaces the ballot of a viewer."
  @spec cast(Award.t(), User.t(), [integer()]) :: {:ok, Ballot.t()} | {:error, :closed | :invalid_picks | Ecto.Changeset.t()}
  def cast(%Award{} = award, %User{id: user_id} = viewer, picks) do
    cond do
      not Award.accepting_ballots?(award) ->
        {:error, :closed}

      not valid_picks?(award, picks) ->
        {:error, :invalid_picks}

      true ->
        (Ballot.for_viewer(award, viewer) || %Ballot{award_id: award.id, user_id: user_id})
        |> Ballot.upsert(%{picks: picks})
        |> tap(fn
          {:ok, _} -> PremiereEcoute.PubSub.broadcast("award:#{award.id}", {:ballot_cast, award.id})
          _ -> :ok
        end)
    end
  end

  defp valid_picks?(%Award{nominees: nominees, top_n: top_n}, picks) when is_list(picks) do
    ids = MapSet.new(nominees, & &1.id)

    picks != [] and length(picks) <= top_n and length(Enum.uniq(picks)) == length(picks) and
      Enum.all?(picks, &MapSet.member?(ids, &1))
  end

  defp valid_picks?(_award, _picks), do: false
end
