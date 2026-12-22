defmodule PremiereEcoute.WrappedTest do
  use PremiereEcoute.DataCase, async: true

  import PremiereEcoute.Wrapped.ListenFixtures
  import PremiereEcoute.Wrapped.WrappedFixtures

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Events.Store
  alias PremiereEcoute.Events.WrappedShared
  alias PremiereEcoute.Events.WrappedViewed
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Wrapped
  alias PremiereEcoute.Wrapped.Card
  alias PremiereEcoute.Wrapped.Recap
  alias PremiereEcoute.Wrapped.Workers.ComputeRecap

  @year Date.utc_today().year

  setup do
    stub_covers()

    {:ok, user: user_fixture(%{twitch: %{user_id: "viewer1"}})}
  end

  describe "community_year/1" do
    setup do
      {:ok, streamer: user_fixture(%{role: :streamer}), admin: user_fixture(%{role: :admin})}
    end

    defp held(user, attrs) do
      started_at = DateTime.new!(Date.new!(@year, 6, 1), ~T[20:00:00])
      {:ok, session} = ListeningSession.create(Map.merge(%{user_id: user.id, status: :stopped, started_at: started_at}, attrs))
      session
    end

    test "counts the finished sessions of the year of every streamer, not of the admins", %{streamer: streamer, admin: admin} do
      held(streamer, %{source: :free, name: "One"})
      held(user_fixture(%{role: :streamer}), %{source: :free, name: "Two"})

      held(admin, %{source: :free, name: "Of an admin"})
      held(streamer, %{source: :free, name: "Not finished", status: :active})
      held(streamer, %{source: :free, name: "Last year", started_at: DateTime.new!(Date.new!(@year - 1, 12, 31), ~T[23:59:59])})

      assert %{sessions: 2} = Wrapped.community_year(@year)
      assert %{sessions: 1} = Wrapped.community_year(@year - 1)
    end

    test "counts the completed collections of the year of every streamer, not of the admins", %{streamer: streamer, admin: admin} do
      collection_session_fixture(streamer, %{status: :completed})
      collection_session_fixture(streamer, %{status: :active})
      collection_session_fixture(admin, %{status: :completed})

      assert %{collections: 1} = Wrapped.community_year(@year)
      assert %{collections: 0} = Wrapped.community_year(@year - 1)
    end

    test "counts the albums and the artists added during the year, whenever they came out" do
      before = %{albums: Repo.aggregate(Album, :count), artists: Repo.aggregate(Artist, :count)}
      album_record(1, %{release_date: ~D[1999-01-01]})
      added = Repo.aggregate(Artist, :count) - before.artists

      assert added > 0
      assert %{albums: albums, artists: artists} = Wrapped.community_year(@year)
      assert {albums, artists} == {before.albums + 1, before.artists + added}
      assert %{albums: 0, artists: 0} = Wrapped.community_year(@year - 1)
    end
  end

  describe "context module delegations" do
    test "delegates year? to Recap.year?/1" do
      assert Wrapped.year?(@year)
      refute Wrapped.year?(2025)
    end

    test "delegates get_recap to Recap.current/2", %{user: user} do
      recap = recap_fixture(user, @year)

      assert Wrapped.get_recap(user, @year).id == recap.id
      refute Wrapped.get_recap(user, @year - 1)
    end

    test "delegates get_shared_recap to Recap.shared/2", %{user: user} do
      recap = recap_fixture(user, @year)

      assert Wrapped.get_shared_recap(@year, recap.share_token).id == recap.id
      refute Wrapped.get_shared_recap(@year, "unknown")
    end

    test "delegates delete_recap to Recap.delete/1", %{user: user} do
      recap = recap_fixture(user, @year)

      assert {:ok, %Recap{}} = Wrapped.delete_recap(recap)
      refute Wrapped.get_recap(user, @year)
    end

    test "delegates topic to ComputeRecap.topic/1", %{user: user} do
      assert Wrapped.topic(user) == "wrapped:#{user.id}"
    end

    test "delegates compute to ComputeRecap.compute/2", %{user: user} do
      assert {:ok, %Recap{cards: []}} = Wrapped.compute(user, @year)
      assert Wrapped.get_recap(user, @year)
    end

    test "delegates request_recap to ComputeRecap.request/2", %{user: user} do
      Oban.Testing.with_testing_mode(:manual, fn ->
        assert {:ok, %Oban.Job{}} = Wrapped.request_recap(user, @year)

        assert_enqueued worker: ComputeRecap, args: %{"user_id" => user.id, "year" => @year}
      end)
    end

    test "delegates schedule to ComputeRecap.schedule/1", %{user: user} do
      listened(user_fixture(%{role: :streamer}), 1, ["8"])

      assert Wrapped.schedule(@year) == :ok
      assert Wrapped.get_recap(user, @year)
    end

    test "delegates cards to BuildCards.cards/1" do
      assert [%Card{type: :year_in_music} | _] = Wrapped.cards(for n <- 1..3, do: album_listen(n, %{score: 8.0}))
    end

    test "delegates demo_cards to BuildCards.demo_cards/0" do
      for n <- 1..3, do: album_record(n)

      assert [%{"type" => "year_in_music"} | _] = Wrapped.demo_cards()
    end

    test "delegates previews to ResolvePreviews.previews/1" do
      assert Wrapped.previews([%{"previews" => [%{"artist" => "a", "name" => "t"}]}, %{"previews" => []}]) == [[], []]
    end

    test "delegates viewed and shared to TrackUsage", %{user: user} do
      recap = recap_fixture(user, @year)

      assert Wrapped.viewed(recap) == :ok
      assert Wrapped.shared(recap) == :ok

      assert [%WrappedViewed{year: @year}, %WrappedShared{year: @year}] = Store.read("wrapped_recap-#{user.id}")
    end
  end
end
