defmodule PremiereEcoute.Sessions.PlanningTest do
  @moduledoc false

  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.ListeningSession

  @friday ~D[2027-05-14]

  setup do
    {:ok, user: user_fixture(%{role: :streamer})}
  end

  defp add(user, attrs \\ %{}) do
    id = System.unique_integer([:positive])

    {:ok, pick} =
      Backlog.add_entry(user.id, Map.merge(%{album_id: "album-#{id}", name: "Album #{id}", artist: "Artist"}, attrs))

    pick
  end

  defp waiting(user, release, attrs \\ %{}), do: add(user, Map.merge(%{album_id: nil, release: release}, attrs))

  defp plan(user, pick, date, opts \\ []) do
    {:ok, pick} = Backlog.plan_entry(user.id, pick.id, date, opts)
    pick
  end

  defp stopped(user, pick, started_at) do
    {:ok, album} = Album.create(album_fixture(%{provider_ids: %{spotify: pick.album_id}}))
    session = session_fixture(%{user_id: user.id, album_id: album.id, status: :stopped, started_at: started_at})
    :ok = Backlog.link_session(ListeningSession.preload(session))
    {:ok, pick} = Backlog.get_entry(user.id, pick.id)
    pick
  end

  defp day(user, date), do: user.id |> Backlog.planned_on(date) |> Enum.map(& &1.id)

  describe "plan_entry/4" do
    test "puts entries on a day, in the order they come", %{user: user} do
      [a, b] = [add(user), add(user)]
      plan(user, a, @friday)
      plan(user, b, @friday)

      assert day(user, @friday) == [a.id, b.id]
    end

    test "moves an entry to another day, and out of the planning", %{user: user} do
      pick = add(user)
      plan(user, pick, @friday)

      assert plan(user, pick, ~D[2027-05-15]).planned_on == ~D[2027-05-15]
      assert day(user, @friday) == []

      assert plan(user, pick, nil).planned_on == nil
      assert day(user, ~D[2027-05-15]) == []
    end

    test "puts an entry before another one of the day", %{user: user} do
      [a, b, c] = for _ <- 1..3, do: add(user)
      for pick <- [a, b, c], do: plan(user, pick, @friday)

      plan(user, c, @friday, before: a.id)
      assert day(user, @friday) == [c.id, a.id, b.id]

      plan(user, c, @friday)
      assert day(user, @friday) == [a.id, b.id, c.id]
    end

    test "does not touch the entries of someone else", %{user: user} do
      pick = add(user)

      assert Backlog.plan_entry(user_fixture().id, pick.id, @friday) == {:error, :not_found}
    end

    test "tells of the change", %{user: user} do
      pick = add(user)
      Backlog.subscribe(user.id)
      plan(user, pick, @friday)

      assert_receive :backlog_changed
    end
  end

  describe "warnings/1" do
    test "there are none for an album on Spotify, nor without a date", %{user: user} do
      assert Backlog.warnings(plan(user, add(user), @friday)) == []
      assert Backlog.warnings(waiting(user, "2027")) == []
    end

    test "an album planned before its release", %{user: user} do
      for release <- ["2027-05-15", "2027-06", "2027-Q3", "2028"] do
        assert Backlog.warnings(plan(user, waiting(user, release), @friday)) == [:before_release], release
      end

      estimated = waiting(user, "2027-05-15", %{release_estimated: true})
      assert Backlog.warnings(plan(user, estimated, @friday)) == [:before_release]
    end

    test "an album whose release is not sure by that day", %{user: user} do
      for release <- ["2027-05", "2027-Q2", "2027", nil] do
        assert Backlog.warnings(plan(user, waiting(user, release), @friday)) == [:unconfirmed_release], inspect(release)
      end

      estimated = waiting(user, "2027-05-14", %{release_estimated: true})
      assert Backlog.warnings(plan(user, estimated, @friday)) == [:unconfirmed_release]
    end

    test "none on the day of a known release, nor after its period", %{user: user} do
      for release <- ["2027-05-14", "2027-04", "2027-Q1", "2026"] do
        assert Backlog.warnings(plan(user, waiting(user, release), @friday)) == [], release
      end
    end
  end

  describe "missed?/2" do
    test "is an entry whose day is over without a session", %{user: user} do
      pick = plan(user, add(user), @friday)

      refute Backlog.missed?(pick, @friday)
      assert Backlog.missed?(pick, ~D[2027-05-15])
      refute Backlog.missed?(add(user), ~D[2027-05-15])
      refute Backlog.missed?(stopped(user, pick, ~U[2027-05-14 20:00:00Z]), ~D[2027-05-15])
    end
  end

  describe "day/2" do
    test "is the day it was listened to once done, in the timezone of the streamer", %{user: user} do
      pick = plan(user, add(user), @friday)
      assert Backlog.day(pick, "Europe/Paris") == @friday

      done = stopped(user, pick, ~U[2027-05-15 22:30:00Z])
      assert Backlog.day(done, "Europe/Paris") == ~D[2027-05-16]
      assert Backlog.day(add(user), "Europe/Paris") == nil
    end
  end

  describe "planned entries" do
    test "are not drawn at random", %{user: user} do
      plan(user, add(user), @friday)

      assert Backlog.random_entry(user.id) == nil
    end

    test "are no longer planned when a done album is added again", %{user: user} do
      pick = user |> plan(add(user), @friday) |> then(&stopped(user, &1, ~U[2027-05-14 20:00:00Z]))

      {:ok, again} = Backlog.add_entry(user.id, %{album_id: pick.album_id, name: pick.name, artist: pick.artist})
      assert again.planned_on == nil
    end

    test "keep their day when they become the entry of the same album", %{user: user} do
      existing = add(user, %{album_id: "r9"})
      waiting = plan(user, waiting(user, "2027"), @friday)

      {:ok, linked} = Backlog.link_album(user.id, waiting.id, %{album_id: "r9", name: "R9", artist: "Rihanna"})
      assert {linked.id, linked.planned_on} == {existing.id, @friday}
    end
  end
end
