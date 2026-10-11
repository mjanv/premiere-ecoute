defmodule PremiereEcoute.Sessions.ListeningSession.PendingJobsTest do
  use PremiereEcoute.DataCase, async: false

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.ListeningSessionWorker
  alias PremiereEcouteCore.Cache

  setup_all do
    start_supervised({Cache, name: :sessions})
    :ok
  end

  setup do
    Cache.clear(:sessions)
    user = user_fixture(%{twitch: %{user_id: "1234"}})
    {:ok, album} = Album.create_if_not_exists(album_fixture())
    {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id, source: :album, status: :stopped})
    %{user: user, session: session}
  end

  describe "next_track/1 and previous_track/1" do
    test "refuse a session that is not active", %{session: session} do
      session = ListeningSession.get(session.id)

      assert_raise FunctionClauseError, fn -> ListeningSession.next_track(session) end
      assert_raise FunctionClauseError, fn -> ListeningSession.previous_track(session) end
    end
  end

  describe "perform/1 on a stopped session" do
    test "next_track is a no-op", %{user: user, session: session} do
      assert :ok =
               perform_job(ListeningSessionWorker, %{
                 "action" => "next_track",
                 "user_id" => user.id,
                 "session_id" => session.id
               })

      assert ListeningSession.get(session.id).current_track_id == nil
    end

    test "open_album does not open votes", %{user: user, session: session} do
      assert :ok =
               perform_job(ListeningSessionWorker, %{
                 "action" => "open_album",
                 "user_id" => user.id,
                 "session_id" => session.id
               })

      assert {:ok, nil} = Cache.get(:sessions, user.twitch.user_id)
    end
  end

  describe "perform/1 on an active session" do
    test "next_track is a no-op when the expected track is stale", %{user: user, session: session} do
      {:ok, _} = ListeningSession.update(session, %{status: :active})

      assert :ok =
               perform_job(ListeningSessionWorker, %{
                 "action" => "next_track",
                 "user_id" => user.id,
                 "session_id" => session.id,
                 "track_id" => -1
               })

      assert ListeningSession.get(session.id).current_track_id == nil
    end
  end

  describe "cancel_pending/2" do
    test "cancels only pending jobs of the session", %{session: session} do
      Oban.Testing.with_testing_mode(:manual, fn -> cancel_pending_check(session) end)
    end

    defp cancel_pending_check(session) do
      insert = fn args -> Oban.insert!(ListeningSessionWorker.new(args, schedule_in: 3600)) end

      mine = insert.(%{action: "next_track", session_id: session.id, user_id: 1})
      open = insert.(%{action: "open_album", session_id: session.id, user_id: 1})
      other = insert.(%{action: "next_track", session_id: session.id + 1, user_id: 1})

      assert {:ok, 1} = ListeningSessionWorker.cancel_pending(session.id, ["next_track"])
      assert Repo.reload!(mine).state == "cancelled"
      assert Repo.reload!(open).state == "scheduled"
      assert Repo.reload!(other).state == "scheduled"

      assert {:ok, 1} = ListeningSessionWorker.cancel_pending(session.id)
      assert Repo.reload!(open).state == "cancelled"
    end
  end
end
