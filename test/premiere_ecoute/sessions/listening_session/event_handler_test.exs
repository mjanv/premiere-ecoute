defmodule PremiereEcoute.Sessions.ListeningSession.EventHandlerTest do
  use PremiereEcoute.DataCase, async: true

  import PremiereEcoute.Discography.SingleFixtures

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Discography.Album.Track
  alias PremiereEcoute.Discography.Single
  alias PremiereEcoute.Sessions.ListeningSession.EventHandler
  alias PremiereEcoute.Sessions.ListeningSession.Events.NextTrackStarted
  alias PremiereEcoute.Sessions.ListeningSession.Events.SessionPrepared
  alias PremiereEcoute.Sessions.ListeningSession.Events.SessionStarted
  alias PremiereEcoute.Sessions.ListeningSession.Events.SessionStopped
  alias PremiereEcoute.Sessions.ListeningSession.Events.TrackCaptured
  alias PremiereEcoute.Sessions.ListeningSession.Workers.MissedSessionNotificationWorker
  alias PremiereEcoute.Sessions.ListeningSessionWorker
  alias PremiereEcoute.Sessions.Workers.CheckUploadWorker

  @cooldown Application.compile_env(:premiere_ecoute, PremiereEcoute.Sessions)[:vote_cooldown]

  describe "dispatch/1 - SessionStarted :track" do
    test "schedules open_track immediately and promo message, broadcasts session_started" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id, status: :active})

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%SessionStarted{
          source: :track,
          session_id: session.id,
          user_id: user.id
        })

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{"action" => "open_track", "session_id" => session.id},
                        scheduled_at: DateTime.add(DateTime.utc_now(), 0, :second)

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{"action" => "send_instructions", "user_id" => user.id},
                        scheduled_at: DateTime.add(DateTime.utc_now(), 15, :second)

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{"action" => "send_promo_message", "user_id" => user.id},
                        scheduled_at: DateTime.add(DateTime.utc_now(), 30, :second)
      end)
    end
  end

  describe "dispatch/1 - SessionPrepared :clip" do
    test "broadcasts session_prepared on the user's playback topic" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id, status: :preparing})

      PremiereEcoute.PubSub.subscribe("playback:#{user.id}")

      EventHandler.dispatch(%SessionPrepared{
        source: :clip,
        session_id: session.id,
        user_id: user.id
      })

      assert_receive {:session_prepared, session_id}
      assert session_id == session.id
    end
  end

  describe "dispatch/1 - SessionStarted :clip" do
    test "schedules open_clip immediately and promo message, broadcasts session_started" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id, status: :active})

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%SessionStarted{
          source: :clip,
          session_id: session.id,
          user_id: user.id
        })

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{"action" => "open_clip", "session_id" => session.id},
                        scheduled_at: DateTime.add(DateTime.utc_now(), 0, :second)

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{"action" => "send_instructions", "user_id" => user.id},
                        scheduled_at: DateTime.add(DateTime.utc_now(), 15, :second)

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{"action" => "send_promo_message", "user_id" => user.id},
                        scheduled_at: DateTime.add(DateTime.utc_now(), 30, :second)
      end)
    end

    test "broadcasts session_started on the user's playback topic" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id, status: :active})

      PremiereEcoute.PubSub.subscribe("playback:#{user.id}")

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%SessionStarted{
          source: :clip,
          session_id: session.id,
          user_id: user.id
        })
      end)

      assert_receive {:session_started, session_id}
      assert session_id == session.id
    end
  end

  describe "dispatch/1 - SessionStarted :free" do
    test "schedules promo message and broadcasts session_started" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id, status: :active})

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%SessionStarted{
          source: :free,
          session_id: session.id,
          user_id: user.id
        })

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{"action" => "send_promo_message", "user_id" => user.id},
                        scheduled_at: DateTime.add(DateTime.utc_now(), 60, :second)
      end)
    end
  end

  describe "dispatch/1 - SessionStopped" do
    test "schedules send_session_link job 20 seconds after session stops" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id, status: :active})

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%PremiereEcoute.Sessions.ListeningSession.Events.SessionStopped{
          session_id: session.id,
          user_id: user.id
        })

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{"action" => "send_session_link", "session_id" => session.id, "user_id" => user.id},
                        scheduled_at: DateTime.add(DateTime.utc_now(), 20, :second)
      end)
    end

    test "enqueues a missed-session notification job for each follower who did not vote" do
      streamer = user_fixture(%{role: :streamer})
      follower = user_fixture(%{role: :viewer, twitch: %{user_id: "twitch_viewer_handler"}})
      {:ok, _} = Accounts.follow(follower, streamer)
      session = session_fixture(%{user_id: streamer.id, status: :active})

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%PremiereEcoute.Sessions.ListeningSession.Events.SessionStopped{
          session_id: session.id,
          user_id: streamer.id
        })

        assert_enqueued worker: MissedSessionNotificationWorker,
                        args: %{"session_id" => session.id, "user_id" => follower.id}
      end)
    end
  end

  describe "dispatch/1 - SessionStopped upload checks" do
    defp streamer_with_replays(reminders_enabled) do
      user = user_fixture(%{role: :streamer})

      {:ok, user} =
        User.edit_user_profile(user, %{
          video_settings: %{channels: [%{label: "Main", youtube_channel_id: "UC" <> String.duplicate("a", 22)}]}
        })

      channel_id = hd(user.profile.video_settings.channels).id

      {:ok, user} =
        User.edit_user_profile(User.get!(user.id), %{video_settings: %{replays: [%{name: "raw", channel_id: channel_id}]}})

      {:ok, user} =
        User.edit_user_profile(User.get!(user.id), %{video_settings: %{reminders_enabled: reminders_enabled}})

      user
    end

    defp stopped_session(user) do
      session_fixture(%{user_id: user.id, status: :stopped, ended_at: DateTime.utc_now(:second)})
    end

    defp stop(session, user) do
      EventHandler.dispatch(%PremiereEcoute.Sessions.ListeningSession.Events.SessionStopped{
        session_id: session.id,
        user_id: user.id
      })
    end

    test "schedules the check of each replay when the streamer enabled upload reminders" do
      user = streamer_with_replays(true)
      session = stopped_session(user)
      [replay] = user.profile.video_settings.replays

      Oban.Testing.with_testing_mode(:manual, fn ->
        stop(session, user)

        assert_enqueued worker: CheckUploadWorker, args: %{"session_id" => session.id, "replay_id" => replay.id}
      end)
    end

    test "schedules nothing when upload reminders are off" do
      user = streamer_with_replays(false)
      session = stopped_session(user)

      Oban.Testing.with_testing_mode(:manual, fn ->
        stop(session, user)

        refute_enqueued worker: CheckUploadWorker
      end)
    end
  end

  describe "dispatch/1 - NextTrackStarted album" do
    test "schedules open_album after cooldown for a normal-length track" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id, status: :active})
      track = %{duration_ms: @cooldown * 1000 * 2 + 1}

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%NextTrackStarted{
          source: :album,
          session_id: session.id,
          user_id: user.id,
          track: track
        })

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{"action" => "open_album", "session_id" => session.id},
                        scheduled_at: DateTime.add(DateTime.utc_now(), @cooldown, :second)
      end)
    end

    test "schedules open_album after 5 seconds for a short track" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id, status: :active})
      track = %{duration_ms: @cooldown * 1000 * 2}

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%NextTrackStarted{
          source: :album,
          session_id: session.id,
          user_id: user.id,
          track: track
        })

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{"action" => "open_album", "session_id" => session.id},
                        scheduled_at: DateTime.add(DateTime.utc_now(), 5, :second)
      end)
    end
  end

  describe "dispatch/1 - Twitch markers" do
    test "numbers the Twitch marker of an album track" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id, status: :active, options: %{"twitch_markers" => true}})

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%NextTrackStarted{
          source: :album,
          session_id: session.id,
          user_id: user.id,
          track: %Track{name: "Come Together", track_number: 1, duration_ms: 259_000}
        })

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{
                          "action" => "create_twitch_marker",
                          "user_id" => user.id,
                          "session_id" => session.id,
                          "description" => "#1 - Come Together"
                        }
      end)
    end

    test "names the Twitch marker of a track other than an album track after its name only" do
      user = user_fixture()
      {:ok, single} = single_fixture(%{name: "Come Together"}) |> Single.create()

      session =
        session_fixture(%{
          user_id: user.id,
          source: :free,
          single_id: single.id,
          status: :active,
          options: %{"twitch_markers" => true}
        })

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%TrackCaptured{session_id: session.id, user_id: user.id, single_id: single.id})

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{
                          "action" => "create_twitch_marker",
                          "user_id" => user.id,
                          "session_id" => session.id,
                          "description" => "Come Together"
                        }
      end)
    end

    test "creates no Twitch marker when the option is off" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id, status: :active})

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%NextTrackStarted{
          source: :album,
          session_id: session.id,
          user_id: user.id,
          track: %{name: "Come Together", duration_ms: 259_000}
        })

        refute_enqueued worker: ListeningSessionWorker, args: %{"action" => "create_twitch_marker"}
      end)
    end

    test "creates a Twitch marker when the session starts and when it stops" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id, status: :active, options: %{"twitch_markers" => true}})

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%SessionStarted{source: :track, session_id: session.id, user_id: user.id})

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{"action" => "create_twitch_marker", "session_id" => session.id}
      end)

      Oban.Testing.with_testing_mode(:manual, fn ->
        EventHandler.dispatch(%SessionStopped{session_id: session.id, user_id: user.id})

        assert_enqueued worker: ListeningSessionWorker,
                        args: %{"action" => "create_twitch_marker", "session_id" => session.id}
      end)
    end
  end
end
