defmodule PremiereEcoute.Wrapped.Services.PrepareDrafts do
  @moduledoc """
  Computes the Wrapped of the viewers of the chat who have no account, so that it is there when they first log in.

  A viewer who voted since their draft was computed still gets it at once, and a refresh is enqueued: during a live, everyone votes right before logging in.
  """

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Sessions
  alias PremiereEcoute.Wrapped.Draft
  alias PremiereEcoute.Wrapped.Recap
  alias PremiereEcoute.Wrapped.Services.ComputeRecap
  alias PremiereEcoute.Wrapped.Workers

  @doc "Computes and stores the draft of a viewer for a year. Nothing for one who has an account by now: their recap is computed for them."
  @spec prepare(String.t(), integer()) :: {:ok, Draft.t() | nil} | {:error, Ecto.Changeset.t()}
  def prepare(viewer_id, year) do
    if Accounts.get_user_by_twitch_id(viewer_id) do
      {:ok, nil}
    else
      # Before the votes are read: one cast meanwhile makes the draft outdated
      now = DateTime.utc_now(:second)
      cards = ComputeRecap.cards(viewer_id, year)

      Draft.store(viewer_id, year, %{cards: cards, version: Recap.version(), computed_at: now})
    end
  end

  @doc "Enqueues the draft of every viewer without account who voted on an album or a single during a year, at low priority."
  @spec schedule(integer()) :: :ok
  def schedule(year), do: year |> Sessions.list_guest_voters() |> Enum.map(&elem(&1, 0)) |> enqueue(year)

  @doc "Same as `schedule/1`, for the viewers without a draft and those who voted since theirs was computed."
  @spec schedule_missing(integer()) :: :ok
  def schedule_missing(year) do
    computed = Draft.computed(year)

    year
    |> Sessions.list_guest_voters()
    |> Enum.reject(fn {viewer_id, voted_at} -> up_to_date?(computed[viewer_id], voted_at) end)
    |> Enum.map(&elem(&1, 0))
    |> enqueue(year)
  end

  defp enqueue(viewer_ids, year) do
    viewer_ids
    |> Enum.map(&%{viewer_id: &1, year: year})
    |> Workers.PrepareDraft.start(priority: 9)

    :ok
  end

  @doc """
  Gives the recap of a user for a year if there is one, or makes it from their draft. `nil` when it is still to be computed.

  Safe to call on each visit, by several pages at once.
  """
  @spec claim(User.t(), integer()) :: Recap.t() | nil
  def claim(%User{twitch: %{user_id: viewer_id}} = user, year) when is_binary(viewer_id) do
    with nil <- Recap.current(user, year) do
      {_, outcome} = Repo.transaction(fn -> viewer_id |> Draft.take(year) |> convert(user) end)

      # After the transaction, so that the job finds the recap; after the viewers who wait for theirs
      if outcome == :outdated, do: Workers.ComputeRecap.start(%{user_id: user.id, year: year}, priority: 9)

      # Read again, whoever stored it: another page of the same viewer may have taken the draft first
      Recap.current(user, year)
    end
  end

  def claim(%User{} = user, year), do: Recap.current(user, year)

  defp convert(nil, _user), do: :none

  defp convert(%Draft{} = draft, user) do
    case freshness(draft) do
      :unusable -> :none
      freshness -> store(draft, user, freshness)
    end
  end

  defp store(draft, user, freshness) do
    case Recap.store(user.id, draft.year, Map.take(draft, [:cards, :version, :computed_at])) do
      {:ok, _recap} -> freshness
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  # Without cards, a vote cast since may be the one that was missing: nothing to show meanwhile
  defp freshness(%Draft{cards: cards} = draft) do
    voted_at = Sessions.last_vote_at(draft.viewer_id, draft.year)

    cond do
      draft.version != Recap.version() or is_nil(voted_at) -> :unusable
      up_to_date?(draft.computed_at, voted_at) -> :fresh
      cards == [] -> :unusable
      true -> :outdated
    end
  end

  defp up_to_date?(nil, _voted_at), do: false
  defp up_to_date?(computed_at, voted_at), do: DateTime.compare(computed_at, voted_at) == :gt
end
