defmodule PremiereEcoute.Wrapped.Workers.PrepareDraftTest do
  # Same Twitch ids and albums as the other Wrapped tests: run together, their transactions deadlock on the unique indexes
  use PremiereEcoute.DataCase, async: false

  import PremiereEcoute.Wrapped.WrappedFixtures

  alias PremiereEcoute.Wrapped
  alias PremiereEcoute.Wrapped.Draft
  alias PremiereEcoute.Wrapped.Workers.PrepareDraft
  alias PremiereEcoute.Wrapped.Workers.ScheduleRecaps

  setup do
    stub_covers()
    streamer = user_fixture(%{role: :streamer})
    for n <- 1..2, do: listened(streamer, n, ["8"], voted_at: ~U[2026-06-01 20:00:00Z])

    :ok
  end

  test "stores the draft of the viewer" do
    assert perform_job(PrepareDraft, %{viewer_id: "viewer1", year: 2026}) == :ok

    assert [%Draft{viewer_id: "viewer1", cards: [_ | _]}] = Repo.all(Draft)
    assert Wrapped.count_drafts(2026) == 1
  end

  test "is part of the daily run during the campaign, which clears the drafts once it is over" do
    assert perform_job(ScheduleRecaps, %{today: "2026-12-20"}) == :ok
    assert [%Draft{viewer_id: "viewer1"}] = Repo.all(Draft)

    assert perform_job(ScheduleRecaps, %{today: "2027-02-01"}) == :ok
    assert Repo.all(Draft) == []
  end

  test "is part of the computation of a given year" do
    assert perform_job(ScheduleRecaps, %{year: 2026}) == :ok

    assert [%Draft{viewer_id: "viewer1"}] = Repo.all(Draft)
  end
end
