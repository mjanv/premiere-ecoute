defmodule PremiereEcoute.Wrapped.Services.PrepareDraftsTest do
  # Same Twitch ids and albums as the other Wrapped tests: run together, their transactions deadlock on the unique indexes
  use PremiereEcoute.DataCase, async: false

  import PremiereEcoute.Wrapped.WrappedFixtures

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.Scope
  alias PremiereEcoute.Wrapped.Draft
  alias PremiereEcoute.Wrapped.Recap
  alias PremiereEcoute.Wrapped.Services.ComputeRecap
  alias PremiereEcoute.Wrapped.Services.PrepareDrafts
  alias PremiereEcoute.Wrapped.Workers

  @year 2026
  @before ~U[2026-06-01 20:00:00Z]

  setup do
    stub_covers()

    {:ok, streamer: user_fixture(%{role: :streamer})}
  end

  defp albums(streamer, numbers, opts \\ []) do
    for n <- numbers, do: listened(streamer, n, ["8", "6"], Keyword.merge([voted_at: @before], opts))
  end

  defp log_in(viewer_id \\ "viewer1"), do: user_fixture(%{twitch: %{user_id: viewer_id}})

  defp manual(fun), do: Oban.Testing.with_testing_mode(:manual, fun)

  describe "prepare/2" do
    test "stores the cards the viewer would get with an account", %{streamer: streamer} do
      albums(streamer, 1..3)

      assert {:ok, %Draft{viewer_id: "viewer1", year: @year}} = PrepareDrafts.prepare("viewer1", @year)
      draft = Repo.get_by!(Draft, viewer_id: "viewer1")
      {:ok, recap} = ComputeRecap.compute(log_in(), @year)

      assert [%{"type" => "year_in_music"} | _] = draft.cards
      assert draft.cards == recap.cards
    end

    test "replaces the previous draft", %{streamer: streamer} do
      albums(streamer, 1..2)
      {:ok, _} = PrepareDrafts.prepare("viewer1", @year)
      albums(streamer, [3])
      {:ok, _} = PrepareDrafts.prepare("viewer1", @year)

      assert [%Draft{cards: [%{"data" => %{"albums" => 3}} | _]}] = Repo.all(Draft)
    end

    test "stores nothing for a viewer who has an account by now", %{streamer: streamer} do
      albums(streamer, 1..2)
      log_in()

      assert PrepareDrafts.prepare("viewer1", @year) == {:ok, nil}
      assert Repo.all(Draft) == []
    end
  end

  describe "schedule/1 and schedule_missing/1" do
    test "enqueue the voters without account only, after everyone else", %{streamer: streamer} do
      albums(streamer, [1], others: [{"viewer2", "5"}])
      log_in("viewer2")

      manual(fn ->
        assert PrepareDrafts.schedule(@year) == :ok
        assert PrepareDrafts.schedule(@year + 1) == :ok

        assert [%Oban.Job{args: args, priority: 9, queue: "wrapped"}] = all_enqueued(worker: Workers.PrepareDraft)
        assert args == %{"viewer_id" => "viewer1", "year" => @year}
      end)
    end

    test "leave out the sessions a viewer requested and the playlists", %{streamer: streamer} do
      albums(streamer, [1])
      Repo.update_all(PremiereEcoute.Sessions.ListeningSession, set: [options: %{"submitter" => "someone"}])

      manual(fn ->
        PrepareDrafts.schedule(@year)
        refute_enqueued worker: Workers.PrepareDraft
      end)
    end

    test "schedule_missing/1 skips the drafts without a newer vote", %{streamer: streamer} do
      albums(streamer, 1..2, others: [{"viewer2", "5"}, {"viewer3", "5"}])
      for viewer <- ["viewer1", "viewer2"], do: {:ok, _} = PrepareDrafts.prepare(viewer, @year)
      Repo.update_all(from(d in Draft, where: d.viewer_id == "viewer2"), set: [computed_at: ~U[2026-05-01 00:00:00Z]])

      manual(fn ->
        assert PrepareDrafts.schedule_missing(@year) == :ok

        assert [worker: Workers.PrepareDraft] |> all_enqueued() |> Enum.map(& &1.args["viewer_id"]) |> Enum.sort() ==
                 ["viewer2", "viewer3"]
      end)
    end
  end

  describe "claim/2" do
    test "turns the draft into the recap of the user, without any computation", %{streamer: streamer} do
      albums(streamer, 1..2)
      {:ok, draft} = PrepareDrafts.prepare("viewer1", @year)
      user = log_in()

      manual(fn ->
        assert %Recap{cards: [_ | _] = cards, share_token: token} = PrepareDrafts.claim(user, @year)
        assert is_binary(token)
        assert cards == Jason.decode!(Jason.encode!(draft.cards))
        assert Repo.all(Draft) == []
        assert %Recap{share_token: ^token} = PrepareDrafts.claim(user, @year)

        refute_enqueued worker: Workers.ComputeRecap
      end)
    end

    test "gives an outdated draft at once and enqueues its refresh", %{streamer: streamer} do
      albums(streamer, 1..2)
      {:ok, _} = PrepareDrafts.prepare("viewer1", @year)
      Repo.update_all(Draft, set: [computed_at: ~U[2026-05-01 00:00:00Z]])
      user = log_in()

      manual(fn ->
        assert %Recap{cards: [_ | _]} = PrepareDrafts.claim(user, @year)

        assert [%Oban.Job{args: args, priority: 9}] = all_enqueued(worker: Workers.ComputeRecap)
        assert args == %{"user_id" => user.id, "year" => @year}
      end)
    end

    test "drops an empty draft once the viewer voted again", %{streamer: streamer} do
      albums(streamer, [1])
      {:ok, %Draft{cards: []}} = PrepareDrafts.prepare("viewer1", @year)
      Repo.update_all(Draft, set: [computed_at: ~U[2026-05-01 00:00:00Z]])

      assert PrepareDrafts.claim(log_in(), @year) == nil
    end

    test "keeps an empty draft that is up to date", %{streamer: streamer} do
      albums(streamer, [1])
      {:ok, _} = PrepareDrafts.prepare("viewer1", @year)

      assert %Recap{cards: []} = PrepareDrafts.claim(log_in(), @year)
    end

    test "ignores the votes of another year", %{streamer: streamer} do
      albums(streamer, 1..2)
      {:ok, _} = PrepareDrafts.prepare("viewer1", @year)
      albums(streamer, [3], voted_at: ~U[2027-01-05 20:00:00Z])

      manual(fn ->
        assert %Recap{cards: [_ | _]} = PrepareDrafts.claim(log_in(), @year)
        refute_enqueued worker: Workers.ComputeRecap
      end)
    end

    test "gives nothing for a draft of an older set of cards, of someone else, or whose votes are gone", %{streamer: streamer} do
      albums(streamer, 1..2, others: [{"viewer2", "5"}])
      for viewer <- ["viewer1", "viewer2"], do: {:ok, _} = PrepareDrafts.prepare(viewer, @year)

      assert PrepareDrafts.claim(log_in("viewer3"), @year) == nil
      assert PrepareDrafts.claim(user_fixture(), @year) == nil

      Repo.update_all(from(d in Draft, where: d.viewer_id == "viewer1"), set: [version: 0])
      assert PrepareDrafts.claim(log_in("viewer1"), @year) == nil

      Repo.delete_all(PremiereEcoute.Sessions.Scores.Vote)
      assert PrepareDrafts.claim(log_in("viewer2"), @year) == nil
    end
  end

  describe "deleting an account" do
    test "deletes the draft of its Twitch account", %{streamer: streamer} do
      albums(streamer, 1..2)
      {:ok, _} = PrepareDrafts.prepare("viewer1", @year)

      {:ok, _} = Accounts.delete_account(Scope.for_user(log_in()))

      assert Repo.all(Draft) == []
    end
  end
end
