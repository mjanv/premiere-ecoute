defmodule PremiereEcoute.Sessions.ListeningSession.EventHandler do
  @moduledoc """
  Event handler for listening session events.

  Reacts to session lifecycle events by creating track markers, scheduling worker jobs for vote windows and promo messages, and broadcasting session state changes via PubSub.
  """

  use PremiereEcouteCore.EventBus.Handler
  use Gettext, backend: PremiereEcoute.Gettext

  require Logger

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.Scope
  alias PremiereEcoute.Apis
  alias PremiereEcoute.Apis.Players.PlaybackState
  alias PremiereEcoute.Sessions
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.ListeningSession.Commands.StartListeningSession
  alias PremiereEcoute.Sessions.ListeningSession.Events.NextTrackStarted
  alias PremiereEcoute.Sessions.ListeningSession.Events.PreviousTrackStarted
  alias PremiereEcoute.Sessions.ListeningSession.Events.SessionPrepared
  alias PremiereEcoute.Sessions.ListeningSession.Events.SessionStarted
  alias PremiereEcoute.Sessions.ListeningSession.Events.SessionStopped
  alias PremiereEcoute.Sessions.ListeningSession.Events.TrackCaptured
  alias PremiereEcoute.Sessions.ListeningSession.Events.VoteWindowClosed
  alias PremiereEcoute.Sessions.ListeningSession.Events.VoteWindowOpened
  alias PremiereEcoute.Sessions.ListeningSessionWorker
  alias PremiereEcoute.Sessions.Services.MissedSessionNotification
  alias PremiereEcoute.Sessions.Services.StreamMarker

  event(PremiereEcoute.Sessions.ListeningSession.Events.SessionPrepared)
  event(PremiereEcoute.Sessions.ListeningSession.Events.SessionStarted)
  event(PremiereEcoute.Sessions.ListeningSession.Events.SessionStopped)
  event(PremiereEcoute.Sessions.ListeningSession.Events.NextTrackStarted)
  event(PremiereEcoute.Sessions.ListeningSession.Events.PreviousTrackStarted)
  event(PremiereEcoute.Sessions.ListeningSession.Events.TrackCaptured)
  event(PremiereEcoute.Sessions.ListeningSession.Events.VoteWindowOpened)
  event(PremiereEcoute.Sessions.ListeningSession.Events.VoteWindowClosed)

  @cooldown Application.compile_env(:premiere_ecoute, PremiereEcoute.Sessions)[:vote_cooldown]

  # Spotify playback commands (start/resume/pause) issued while handling a session
  # command are best-effort: `command_handler.ex` never blocks the command on their
  # outcome, and instead stamps the resulting event's `:playback` field with `:failed`.
  # Log it here and flash a non-blocking warning to the user's LiveView process, which
  # is the same process that called `PremiereEcoute.apply/1` (the command bus dispatches
  # events synchronously), so `send(self(), ...)` reaches it directly.
  defp notify_playback_failure(%{playback: :failed, user_id: user_id}) do
    Logger.warning("Spotify playback command failed for user #{user_id}")

    send(self(), {:flash, :warning, gettext("Spotify playback failed. Please switch the song yourself on Spotify.")})
  end

  defp notify_playback_failure(_event), do: :ok

  # Album votes stay open for the whole session: only track votes are closed and reopened on track changes.
  defp reopen_track_vote(%ListeningSession{id: session_id, user_id: user_id} = session, track) do
    unless ListeningSession.album_vote?(session) do
      ListeningSessionWorker.in_seconds(%{action: "close", session_id: session_id, user_id: user_id}, 0)
      open_delay = if track.duration_ms <= @cooldown * 2 * 1000, do: 5, else: @cooldown
      ListeningSessionWorker.in_seconds(%{action: "open_album", session_id: session_id, user_id: user_id}, open_delay)
    end
  end

  @impl true
  def dispatch(%SessionPrepared{source: :track, session_id: session_id, user_id: user_id}) do
    with %Scope{user: %{spotify: spotify}} = scope when not is_nil(spotify) <-
           Scope.for_user(Accounts.get_user!(user_id)),
         session <- ListeningSession.get(session_id),
         {:ok, %PlaybackState{item: %{uri: "spotify:track:" <> track_id}, is_playing: true}} <-
           Apis.cache(:spotify).get_playback_state(scope, PlaybackState.default()),
         true <- track_id == Map.get(session.single.provider_ids, :spotify) do
      PremiereEcoute.apply(%StartListeningSession{source: :track, session_id: session_id, scope: scope, resume: true})
    else
      _ -> :ok
    end
  end

  def dispatch(%SessionPrepared{source: :album, session_id: session_id}) do
    session_id |> ListeningSession.get() |> Backlog.link_session()
  end

  def dispatch(%SessionPrepared{source: :clip, session_id: session_id, user_id: user_id}) do
    PremiereEcoute.PubSub.broadcast("playback:#{user_id}", {:session_prepared, session_id})
    :ok
  end

  def dispatch(%SessionStarted{source: :album, session_id: session_id, user_id: user_id}) do
    session = ListeningSession.get(session_id)
    ListeningSession.add_track_marker(session)

    if ListeningSession.album_vote?(session) do
      ListeningSessionWorker.in_seconds(%{action: "open_album_vote", session_id: session_id, user_id: user_id}, 10)
    end

    StreamMarker.schedule(session, :start)
    ListeningSessionWorker.in_seconds(%{action: "send_instructions", user_id: user_id}, 15)
    ListeningSessionWorker.in_seconds(%{action: "send_promo_message", user_id: user_id}, 30)
    PremiereEcoute.PubSub.broadcast("playback:#{user_id}", {:session_started, session_id})
    :ok
  end

  def dispatch(%SessionStarted{source: :track, session_id: session_id, user_id: user_id} = event) do
    StreamMarker.schedule(ListeningSession.get(session_id), :start)
    notify_playback_failure(event)
    ListeningSessionWorker.in_seconds(%{action: "open_track", session_id: session_id, user_id: user_id}, 0)
    ListeningSessionWorker.in_seconds(%{action: "send_instructions", user_id: user_id}, 15)
    ListeningSessionWorker.in_seconds(%{action: "send_promo_message", user_id: user_id}, 30)
    PremiereEcoute.PubSub.broadcast("playback:#{user_id}", {:session_started, session_id})
    :ok
  end

  def dispatch(%SessionStarted{source: :clip, session_id: session_id, user_id: user_id}) do
    StreamMarker.schedule(ListeningSession.get(session_id), :start)
    ListeningSessionWorker.in_seconds(%{action: "open_clip", session_id: session_id, user_id: user_id}, 0)
    ListeningSessionWorker.in_seconds(%{action: "send_instructions", user_id: user_id}, 15)
    ListeningSessionWorker.in_seconds(%{action: "send_promo_message", user_id: user_id}, 30)
    PremiereEcoute.PubSub.broadcast("playback:#{user_id}", {:session_started, session_id})
    :ok
  end

  def dispatch(%SessionStarted{source: :playlist, session_id: session_id, user_id: user_id} = event) do
    notify_playback_failure(event)
    session = ListeningSession.get(session_id)
    ListeningSession.add_track_marker(session)
    StreamMarker.schedule(session, :start)
    ListeningSessionWorker.in_seconds(%{action: "close", session_id: session_id, user_id: user_id}, 0)
    ListeningSessionWorker.in_seconds(%{action: "open_playlist", session_id: session_id, user_id: user_id}, @cooldown)
    ListeningSessionWorker.in_seconds(%{action: "send_instructions", user_id: user_id}, 15)
    ListeningSessionWorker.in_seconds(%{action: "send_promo_message", user_id: user_id}, 30)
    PremiereEcoute.PubSub.broadcast("playback:#{user_id}", {:session_started, session_id})
    :ok
  end

  def dispatch(%NextTrackStarted{source: :album, session_id: session_id, track: track} = event) do
    notify_playback_failure(event)
    session = ListeningSession.get(session_id)
    ListeningSession.add_track_marker(session)
    StreamMarker.schedule(session, track)
    reopen_track_vote(session, track)
    PremiereEcoute.PubSub.broadcast("session:#{session_id}", {:next_track, track})
    :ok
  end

  def dispatch(%NextTrackStarted{source: :playlist, session_id: session_id, user_id: user_id, track: track} = event) do
    notify_playback_failure(event)
    session = ListeningSession.get(session_id)
    ListeningSession.add_track_marker(session)
    StreamMarker.schedule(session, track)
    ListeningSessionWorker.in_seconds(%{action: "close", session_id: session_id, user_id: user_id}, 0)
    open_delay = if track.duration_ms <= @cooldown * 2 * 1000, do: 5, else: @cooldown
    ListeningSessionWorker.in_seconds(%{action: "open_playlist", session_id: session_id, user_id: user_id}, open_delay)
    PremiereEcoute.PubSub.broadcast("session:#{session_id}", {:next_track, track})
    :ok
  end

  def dispatch(%PreviousTrackStarted{session_id: session_id, track: track} = event) do
    notify_playback_failure(event)
    session = ListeningSession.get(session_id)
    ListeningSession.add_track_marker(session)
    StreamMarker.schedule(session, track)
    reopen_track_vote(session, track)
    PremiereEcoute.PubSub.broadcast("session:#{session_id}", {:previous_track, track})
    :ok
  end

  def dispatch(%SessionStopped{session_id: session_id, user_id: user_id} = event) do
    notify_playback_failure(event)
    StreamMarker.schedule(ListeningSession.get(session_id), :stop)
    ListeningSessionWorker.in_seconds(%{action: "close", session_id: session_id, user_id: user_id}, 0)
    ListeningSessionWorker.in_seconds(%{action: "send_promo_message", user_id: user_id}, 10)
    ListeningSessionWorker.in_seconds(%{action: "send_session_link", session_id: session_id, user_id: user_id}, 20)

    MissedSessionNotification.notify(session_id)

    PremiereEcoute.PubSub.broadcast("session:#{session_id}", :stop)
    PremiereEcoute.PubSub.broadcast("playback:#{user_id}", {:session_stopped, session_id})

    schedule_upload_checks(session_id)
  end

  def dispatch(%SessionStarted{source: :free, session_id: session_id, user_id: user_id}) do
    StreamMarker.schedule(ListeningSession.get(session_id), :start)
    ListeningSessionWorker.in_minutes(%{action: "send_promo_message", user_id: user_id}, 1)
    PremiereEcoute.PubSub.broadcast("playback:#{user_id}", {:session_started, session_id})
    :ok
  end

  def dispatch(%TrackCaptured{session_id: session_id, user_id: _user_id}) do
    session = ListeningSession.get(session_id)
    ListeningSession.add_track_marker(session)
    StreamMarker.schedule(session, session.single)
    PremiereEcoute.PubSub.broadcast("session:#{session_id}", {:track_captured, session.single})
    :ok
  end

  def dispatch(%VoteWindowOpened{session_id: session_id, user_id: user_id, track_id: track_id, vote_mode: :chat}) do
    ListeningSessionWorker.in_seconds(
      %{action: "open_free", session_id: session_id, user_id: user_id, track_id: track_id},
      0
    )

    :ok
  end

  def dispatch(%VoteWindowOpened{session_id: session_id, user_id: user_id, track_id: track_id, vote_mode: :poll}) do
    ListeningSessionWorker.in_seconds(
      %{action: "open_free_poll", session_id: session_id, user_id: user_id, track_id: track_id},
      0
    )

    :ok
  end

  def dispatch(%VoteWindowClosed{session_id: session_id, user_id: user_id, vote_mode: :chat}) do
    ListeningSessionWorker.in_seconds(%{action: "close", session_id: session_id, user_id: user_id}, 0)
    :ok
  end

  def dispatch(%VoteWindowClosed{session_id: session_id, user_id: user_id, vote_mode: :poll}) do
    ListeningSessionWorker.in_seconds(%{action: "close_poll", session_id: session_id, user_id: user_id}, 0)
    :ok
  end

  def dispatch(_), do: :ok

  # Best effort: the upload reminders must never break the stop of a session.
  defp schedule_upload_checks(session_id) do
    Sessions.schedule_upload_checks(session_id)
  rescue
    error ->
      Logger.error("Upload checks of session #{session_id} were not scheduled: #{Exception.message(error)}")
      :ok
  end
end
