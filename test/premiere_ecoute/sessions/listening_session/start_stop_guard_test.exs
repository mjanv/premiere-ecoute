defmodule PremiereEcoute.Sessions.ListeningSession.StartStopGuardTest do
  use PremiereEcoute.DataCase, async: false

  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.ListeningSession.Commands.StopListeningSession
  alias PremiereEcoute.Sessions.ListeningSession.Events.SessionStopped
  alias PremiereEcouteCore.Cache
  alias PremiereEcouteCore.CommandBus

  alias PremiereEcoute.Apis.Streaming.TwitchApi.Mock, as: TwitchApi

  setup_all do
    start_supervised({Cache, name: :playback})
    :ok
  end

  describe "start/1" do
    test "starts a preparing session" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id})

      assert {:ok, %{status: :active, started_at: %DateTime{}}} = ListeningSession.start(session)
    end

    test "rejects an already active session without resetting started_at" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id})
      {:ok, active} = ListeningSession.start(session)

      assert {:error, :invalid_status} = ListeningSession.start(active)
      assert ListeningSession.get(active.id).started_at == active.started_at
    end

    test "rejects a stopped session" do
      user = user_fixture()
      session = session_fixture(%{user_id: user.id})
      {:ok, active} = ListeningSession.start(session)
      {:ok, stopped} = ListeningSession.stop(active)

      assert {:error, :invalid_status} = ListeningSession.start(stopped)
    end
  end

  describe "handle/1 - StopListeningSession" do
    test "stops the session even when the Twitch unsubscribe fails" do
      user = user_fixture(%{twitch: %{user_id: "1234"}})
      scope = user_scope_fixture(user)

      session =
        session_fixture(%{
          user_id: user.id,
          status: :active,
          source: :free,
          name: "Jam",
          options: %{"spotify_commands_disabled" => true}
        })

      expect(TwitchApi, :unsubscribe, fn _scope, "channel.chat.message" -> {:error, :boom} end)
      stub(TwitchApi, :send_chat_message, fn _scope, _message -> :ok end)

      assert {:ok, stopped, [%SessionStopped{}]} =
               CommandBus.apply(%StopListeningSession{source: session.source, session_id: session.id, scope: scope})

      assert stopped.status == :stopped
      assert ListeningSession.get(session.id).status == :stopped
    end

    test "does not touch Twitch when the session is not active" do
      user = user_fixture(%{twitch: %{user_id: "1234"}})
      scope = user_scope_fixture(user)
      session = session_fixture(%{user_id: user.id})

      assert {:error, _} =
               CommandBus.apply(%StopListeningSession{source: session.source, session_id: session.id, scope: scope})

      assert ListeningSession.get(session.id).status == :preparing
    end
  end
end
