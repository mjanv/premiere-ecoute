defmodule PremiereEcouteWeb.Collections.CollectionSessionLive do
  @moduledoc """
  Collection session curation LiveView.

  Main UI for curating a playlist live. Handles three selection modes:
  - streamer_choice: Keep / Skip / Reject buttons per track
  - viewer_vote: vote bar + countdown timer; streamer finalizes
  - duel: two tracks, viewer picks A or B; streamer finalizes

  Subscribes to PubSub for live vote updates and vote window close events.
  Decision state (kept/rejected/skipped) is read directly from session arrays.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Collections.Components.SessionComponents

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Apis
  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi.Player, as: SpotifyPlayer
  alias PremiereEcoute.Apis.Players.PlaybackState
  alias PremiereEcoute.Apis.PlayerSupervisor
  alias PremiereEcoute.Collections
  alias PremiereEcoute.Collections.CollectionSession
  alias PremiereEcoute.Collections.CollectionSession.Commands.CloseVoteWindow
  alias PremiereEcoute.Collections.CollectionSession.Commands.CompleteCollectionSession
  alias PremiereEcoute.Collections.CollectionSession.Commands.DecideTrack
  alias PremiereEcoute.Collections.CollectionSession.Commands.OpenVoteWindow
  alias PremiereEcoute.Collections.CollectionSession.Commands.StartCollectionSession
  alias PremiereEcouteCore.Cache
  alias PremiereEcouteCore.CommandBus

  # The origin playlist is already the title of a collection without a name
  defp playlists(%{destination_playlist: nil}), do: nil

  defp playlists(%{name: name, origin_playlist: %{title: origin}} = session) when is_binary(name),
    do: "#{origin} → #{session.destination_playlist.title}"

  defp playlists(%{destination_playlist: %{title: destination}}), do: "→ #{destination}"

  @impl true
  def mount(%{"id" => id}, _session, %{assigns: %{current_scope: scope}} = socket) do
    session_id = String.to_integer(id)
    session = Collections.get_session(session_id)

    if is_nil(session) || session.user_id != scope.user.id do
      socket
      |> put_flash(:error, gettext("Collection not found"))
      |> redirect(to: ~p"/collections")
      |> then(fn socket -> {:ok, socket} end)
    else
      if connected?(socket) do
        PremiereEcoute.PubSub.subscribe("collection:#{session_id}")
        PremiereEcoute.PubSub.subscribe("playback:#{scope.user.id}")

        if session.status == :active do
          PlayerSupervisor.start(scope.user.id)
          Process.send_after(self(), :duel_tick, 1000)
        end
      end

      broadcaster_id = scope.user.twitch.user_id
      {tracks, votes_a, votes_b, active_track_id, duel_track_id, vote_open, rewards, redemptions} = load_cache(broadcaster_id)
      next_duel_at = if session.status == :active, do: Collections.next_duel_reminder_at(session_id)

      socket
      |> assign(:session, session)
      |> assign(:session_id, session_id)
      |> assign(:broadcaster_id, broadcaster_id)
      |> assign(:scope, scope)
      |> assign(:tracks, tracks)
      |> assign(:original_tracks, tracks)
      |> assign(:active_track_id, active_track_id)
      |> assign(:duel_track_id, duel_track_id)
      |> assign(:votes_a, votes_a)
      |> assign(:votes_b, votes_b)
      |> assign(:vote_open, vote_open)
      |> assign(:rewards, rewards)
      |> assign(:redemptions, redemptions)
      |> assign(:countdown, nil)
      |> assign(:next_duel_at, next_duel_at)
      |> assign(:duel_countdown_secs, next_duel_at && max(0, DateTime.diff(next_duel_at, DateTime.utc_now(), :second)))
      |> assign(:player_state, if(session.status == :active, do: PlaybackState.default(), else: nil))
      |> assign(:playing_track_id, nil)
      |> assign(:hide_decided, false)
      |> assign(:show_end_modal, false)
      |> assign(:round_mode, :streamer_choice)
      |> assign(:round_durations, %{viewer_vote: 60, duel: 60})
      |> assign(:color_primary, Accounts.profile(scope.user, [:widget_settings, :color_primary]) || "#3b82f6")
      |> assign(:color_secondary, Accounts.profile(scope.user, [:widget_settings, :color_secondary]) || "#f59e0b")
      |> then(fn socket -> {:ok, socket} end)
    end
  end

  # ── Cache helpers ─────────────────────────────────────────────────────────

  defp update_cached_redemptions(broadcaster_id, redemptions) do
    case Cache.get(:collections, broadcaster_id) do
      {:ok, cached} when not is_nil(cached) ->
        Cache.put(:collections, broadcaster_id, Map.put(cached, :redemptions, redemptions))

      _ ->
        :ok
    end
  end

  defp load_cache(broadcaster_id) do
    case Cache.get(:collections, broadcaster_id) do
      {:ok, nil} ->
        {[], 0, 0, nil, nil, false, [], []}

      {:ok, cached} ->
        {
          Map.get(cached, :tracks, []),
          Map.get(cached, :votes_a, 0),
          Map.get(cached, :votes_b, 0),
          Map.get(cached, :active_track_id),
          Map.get(cached, :duel_track_id),
          not is_nil(Map.get(cached, :active_track_id)),
          Map.get(cached, :rewards, []),
          Map.get(cached, :redemptions, [])
        }

      _ ->
        {[], 0, 0, nil, nil, false, [], []}
    end
  end

  # ── PubSub handlers ───────────────────────────────────────────────────────

  @impl true
  def handle_info(:session_started, socket) do
    {tracks, _, _, _, _, _, rewards, redemptions} = load_cache(socket.assigns.broadcaster_id)
    session = Collections.get_session(socket.assigns.session_id)
    Process.send_after(self(), :load_duel_reminder, 500)
    Process.send_after(self(), :duel_tick, 1000)
    {:noreply, assign(socket, tracks: tracks, session: session, rewards: rewards, redemptions: redemptions)}
  end

  @impl true
  def handle_info(:load_duel_reminder, socket) do
    next_duel_at = Collections.next_duel_reminder_at(socket.assigns.session_id)
    secs = next_duel_at && max(0, DateTime.diff(next_duel_at, DateTime.utc_now(), :second))
    {:noreply, assign(socket, next_duel_at: next_duel_at, duel_countdown_secs: secs)}
  end

  @impl true
  def handle_info({:vote_update, %{votes_a: a, votes_b: b}}, socket) do
    {:noreply, assign(socket, votes_a: a, votes_b: b)}
  end

  @impl true
  def handle_info({:vote_closed, _track_id, %{votes_a: a, votes_b: b}}, socket) do
    {:noreply, assign(socket, votes_a: a, votes_b: b, vote_open: false, countdown: nil)}
  end

  @impl true
  def handle_info({:vote_closed, _track_id}, socket) do
    {:noreply, assign(socket, vote_open: false, countdown: nil)}
  end

  @impl true
  def handle_info({:track_decided, _track_id, _decision}, socket) do
    session = Collections.get_session(socket.assigns.session_id)

    {:noreply,
     assign(socket,
       session: session,
       votes_a: 0,
       votes_b: 0,
       active_track_id: nil,
       duel_track_id: nil,
       vote_open: false
     )}
  end

  @impl true
  def handle_info({:session_completed, _kept_count}, socket) do
    session = Collections.get_session(socket.assigns.session_id)
    {:noreply, assign(socket, session: session)}
  end

  @impl true
  def handle_info(:vote_open, socket) do
    {:noreply, assign(socket, vote_open: true)}
  end

  @impl true
  def handle_info({:collection_started, _session_id}, socket), do: {:noreply, socket}

  @impl true
  def handle_info({:redemption_received, redemption}, socket) do
    {:noreply, assign(socket, :redemptions, socket.assigns.redemptions ++ [redemption])}
  end

  @impl true
  def handle_info({:duel_reminder, nil}, socket) do
    {:noreply, assign(socket, next_duel_at: nil, duel_countdown_secs: 0)}
  end

  def handle_info({:duel_reminder, next_duel_at}, socket) do
    secs = max(0, DateTime.diff(next_duel_at, DateTime.utc_now(), :second))
    {:noreply, assign(socket, next_duel_at: next_duel_at, duel_countdown_secs: secs)}
  end

  @impl true
  def handle_info(:duel_tick, %{assigns: %{next_duel_at: nil, duel_countdown_secs: nil}} = socket), do: {:noreply, socket}

  def handle_info(:duel_tick, %{assigns: %{session: %{status: :active}, next_duel_at: nil}} = socket) do
    # reminder fired, waiting for a duel to be launched — keep ticking so badge stays visible
    Process.send_after(self(), :duel_tick, 1000)
    {:noreply, socket}
  end

  def handle_info(:duel_tick, %{assigns: %{session: %{status: :active}, next_duel_at: next_duel_at}} = socket) do
    Process.send_after(self(), :duel_tick, 1000)
    secs = max(0, DateTime.diff(next_duel_at, DateTime.utc_now(), :second))
    {:noreply, assign(socket, :duel_countdown_secs, secs)}
  end

  def handle_info(:duel_tick, socket), do: {:noreply, socket}

  @impl true
  def handle_info({:player, :token_refreshed, scope}, socket) do
    {:noreply, assign(socket, :scope, scope)}
  end

  @impl true
  def handle_info({:player, :start_track, state}, socket) do
    track_id = state.item && String.replace_prefix(state.item.uri || "", "spotify:track:", "")
    {:noreply, assign(socket, player_state: state, playing_track_id: track_id)}
  end

  @impl true
  def handle_info({:player, :stop, state}, socket) do
    {:noreply, assign(socket, player_state: state, playing_track_id: nil)}
  end

  @impl true
  def handle_info({:player, :no_device, state}, socket) do
    {:noreply, assign(socket, player_state: state, playing_track_id: nil)}
  end

  @impl true
  def handle_info({:player, _event, state}, socket) do
    {:noreply, assign(socket, :player_state, state)}
  end

  @impl true
  def handle_info(:tick, %{assigns: %{countdown: nil}} = socket), do: {:noreply, socket}
  def handle_info(:tick, %{assigns: %{countdown: 0}} = socket), do: {:noreply, socket}

  def handle_info(:tick, %{assigns: %{countdown: n}} = socket) do
    Process.send_after(self(), :tick, 1000)
    {:noreply, assign(socket, countdown: n - 1)}
  end

  # ── Commands ─────────────────────────────────────────────────────────────

  @impl true
  def handle_event("start", _params, %{assigns: %{session: session, scope: scope}} = socket) do
    %StartCollectionSession{session_id: session.id, scope: scope}
    |> CommandBus.apply()
    |> case do
      {:ok, started, _events} ->
        {tracks, _, _, _, _, _, rewards, _} = load_cache(socket.assigns.broadcaster_id)
        PlayerSupervisor.start(socket.assigns.scope.user.id)

        {:noreply,
         assign(socket,
           session: started,
           tracks: tracks,
           original_tracks: tracks,
           rewards: rewards,
           player_state: PlaybackState.default()
         )}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, inspect(reason))}
    end
  end

  @impl true
  def handle_event("set_round_mode", %{"mode" => mode}, socket) do
    {:noreply, assign(socket, round_mode: String.to_existing_atom(mode))}
  end

  @impl true
  def handle_event("set_round_duration", %{"value" => duration}, socket) do
    mode = socket.assigns.round_mode
    round_durations = Map.put(socket.assigns.round_durations, mode, String.to_integer(duration))
    {:noreply, assign(socket, round_durations: round_durations)}
  end

  @impl true
  def handle_event("toggle_hide_decided", _params, socket) do
    {:noreply, assign(socket, :hide_decided, not socket.assigns.hide_decided)}
  end

  @impl true
  def handle_event("open_vote", _params, %{assigns: assigns} = socket) do
    %{session: session, scope: scope, tracks: tracks, round_mode: round_mode, round_durations: round_durations} = assigns
    round_duration = Map.get(round_durations, round_mode, 60)
    track = Enum.at(tracks, session.current_index)
    duel = if round_mode == :duel, do: Enum.at(tracks, session.current_index + 1)

    %OpenVoteWindow{
      session_id: session.id,
      scope: scope,
      track_id: track && track.track_id,
      duel_track_id: duel && duel.track_id,
      selection_mode: round_mode,
      vote_duration: round_duration
    }
    |> CommandBus.apply()
    |> case do
      {:ok, _session, _events} ->
        {_, votes_a, votes_b, active_id, duel_id, _, _, _} = load_cache(socket.assigns.broadcaster_id)
        Process.send_after(self(), :tick, 1000)

        {:noreply,
         assign(socket,
           vote_open: true,
           votes_a: votes_a,
           votes_b: votes_b,
           active_track_id: active_id,
           duel_track_id: duel_id,
           countdown: round_duration
         )}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, inspect(reason))}
    end
  end

  @impl true
  def handle_event("close_vote", _params, %{assigns: %{session: session, scope: scope}} = socket) do
    %CloseVoteWindow{session_id: session.id, scope: scope}
    |> CommandBus.apply()
    |> case do
      {:ok, _session, _events} -> {:noreply, assign(socket, vote_open: false, countdown: nil)}
      {:error, reason} -> {:noreply, put_flash(socket, :error, inspect(reason))}
    end
  end

  @impl true
  def handle_event(
        "decide",
        %{"decision" => decision},
        %{assigns: %{session: session, scope: scope, tracks: tracks, round_mode: round_mode}} = socket
      ) do
    decision = String.to_existing_atom(decision)

    case round_mode do
      :streamer_choice ->
        track = Enum.at(tracks, session.current_index)

        %DecideTrack{
          session_id: session.id,
          scope: scope,
          track_id: track && track.track_id,
          decision: decision,
          duel_track_id: nil
        }

      :viewer_vote ->
        track = Enum.at(tracks, session.current_index)

        %DecideTrack{
          session_id: session.id,
          scope: scope,
          track_id: track && track.track_id,
          decision: decision,
          duel_track_id: nil
        }

      :duel ->
        a = Enum.at(tracks, session.current_index)
        b = Enum.at(tracks, session.current_index + 1)

        {winner, loser} =
          case decision do
            :kept -> {a, b}
            :rejected -> {b, a}
          end

        %DecideTrack{
          session_id: session.id,
          scope: scope,
          track_id: winner && winner.track_id,
          decision: :kept,
          duel_track_id: loser && loser.track_id
        }
    end
    |> CommandBus.apply()
    |> case do
      {:ok, session, _events} ->
        socket =
          if round_mode == :duel,
            do: schedule_next_duel_reminder(socket),
            else: socket

        {:noreply,
         assign(socket,
           session: session,
           votes_a: 0,
           votes_b: 0,
           vote_open: false,
           active_track_id: nil,
           duel_track_id: nil,
           countdown: nil,
           playing_track_id: nil
         )}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, inspect(reason))}
    end
  end

  # Duel "keep both" — applies two sequential DecideTrack commands (A then B), each advancing index by 1.
  @impl true
  def handle_event(
        "decide_both",
        _params,
        %{assigns: %{session: session, scope: scope, tracks: tracks}} = socket
      ) do
    a = Enum.at(tracks, session.current_index)
    b = Enum.at(tracks, session.current_index + 1)

    with {:ok, session_a, _} <-
           CommandBus.apply(%DecideTrack{
             session_id: session.id,
             scope: scope,
             track_id: a && a.track_id,
             decision: :kept,
             duel_track_id: nil
           }),
         {:ok, session_b, _} <-
           CommandBus.apply(%DecideTrack{
             session_id: session_a.id,
             scope: scope,
             track_id: b && b.track_id,
             decision: :kept,
             duel_track_id: nil
           }) do
      socket = schedule_next_duel_reminder(socket)

      {:noreply,
       assign(socket,
         session: session_b,
         votes_a: 0,
         votes_b: 0,
         vote_open: false,
         active_track_id: nil,
         duel_track_id: nil,
         countdown: nil,
         playing_track_id: nil
       )}
    else
      {:error, reason} -> {:noreply, put_flash(socket, :error, inspect(reason))}
    end
  end

  @impl true
  def handle_event("open_wikipedia", %{"query" => query}, socket) do
    send_update(PremiereEcouteWeb.Components.WikipediaDrawer, id: "wiki", artist: query)
    {:noreply, socket}
  end

  @impl true
  def handle_event("complete", params, %{assigns: %{session: session, scope: scope}} = socket) do
    %CompleteCollectionSession{
      session_id: session.id,
      scope: scope,
      remove_kept: Map.get(params, "remove_kept") == "true",
      remove_rejected: Map.get(params, "remove_rejected") == "true"
    }
    |> CommandBus.apply()
    |> case do
      {:ok, session, _events} -> {:noreply, assign(socket, session: session, show_end_modal: false)}
      {:error, reason} -> {:noreply, put_flash(socket, :error, inspect(reason))}
    end
  end

  @impl true
  def handle_event(
        "shuffle",
        _params,
        %{assigns: %{broadcaster_id: broadcaster_id, tracks: tracks, session: session}} = socket
      ) do
    {:ok, tracks} = Collections.shuffle_tracklist(session, broadcaster_id, tracks)
    {:noreply, assign(socket, tracks: tracks)}
  end

  @impl true
  def handle_event(
        "restore",
        _params,
        %{assigns: %{broadcaster_id: broadcaster_id, original_tracks: original_tracks, tracks: tracks, session: session}} = socket
      ) do
    {:ok, tracks} = Collections.restore_tracklist(session, broadcaster_id, tracks, original_tracks)
    {:noreply, assign(socket, tracks: tracks)}
  end

  @impl true
  def handle_event(
        "move_to_top",
        %{"index" => index},
        %{assigns: %{broadcaster_id: broadcaster_id, tracks: tracks, session: session}} = socket
      ) do
    {:ok, tracks} = Collections.move_track_to_top(session, String.to_integer(index), broadcaster_id, tracks)
    {:noreply, assign(socket, tracks: tracks)}
  end

  @impl true
  def handle_event(
        "move_up",
        %{"index" => index},
        %{assigns: %{broadcaster_id: broadcaster_id, tracks: tracks, session: session}} = socket
      ) do
    {:ok, tracks} = Collections.reorder_tracklist(session, String.to_integer(index), -1, broadcaster_id, tracks)
    {:noreply, assign(socket, tracks: tracks)}
  end

  @impl true
  def handle_event(
        "move_down",
        %{"index" => index},
        %{assigns: %{broadcaster_id: broadcaster_id, tracks: tracks, session: session}} = socket
      ) do
    {:ok, tracks} = Collections.reorder_tracklist(session, String.to_integer(index), +1, broadcaster_id, tracks)
    {:noreply, assign(socket, tracks: tracks)}
  end

  @impl true
  def handle_event("play_track", _params, %{assigns: %{tracks: tracks, session: session, scope: scope}} = socket) do
    play(Enum.at(tracks, session.current_index), scope, socket)
  end

  @impl true
  def handle_event("play_track_a", _params, %{assigns: %{tracks: tracks, session: session, scope: scope}} = socket) do
    play(Enum.at(tracks, session.current_index), scope, socket)
  end

  @impl true
  def handle_event("play_track_b", _params, %{assigns: %{tracks: tracks, session: session, scope: scope}} = socket) do
    play(Enum.at(tracks, session.current_index + 1), scope, socket)
  end

  @impl true
  def handle_event("stop_playback", _params, %{assigns: %{scope: scope}} = socket) do
    case Apis.spotify().pause_playback(scope) do
      {:ok, _} -> {:noreply, socket}
      {:error, reason} -> {:noreply, put_flash(socket, :error, inspect(reason))}
    end
  end

  @impl true
  def handle_event("toggle_playback", _params, %{assigns: %{scope: scope, player_state: state}} = socket) do
    result =
      case state do
        %{"is_playing" => true} -> SpotifyPlayer.pause_playback(scope)
        _ -> SpotifyPlayer.start_playback(scope, nil)
      end

    case result do
      {:ok, _} -> {:noreply, socket}
      {:error, reason} -> {:noreply, put_flash(socket, :error, inspect(reason))}
    end
  end

  @impl true
  def handle_event("modal_content_click", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_event("show_end_modal", _params, socket) do
    {:noreply, assign(socket, :show_end_modal, true)}
  end

  @impl true
  def handle_event("hide_end_modal", _params, socket) do
    {:noreply, assign(socket, :show_end_modal, false)}
  end

  @impl true
  def handle_event(
        "fulfill_redemption",
        %{"redemption-id" => redemption_id, "reward-id" => reward_id},
        %{assigns: %{scope: scope, broadcaster_id: broadcaster_id, redemptions: redemptions}} = socket
      ) do
    case Apis.twitch().update_redemption_status(scope, reward_id, redemption_id, :fulfilled) do
      {:ok, updated} ->
        redemptions = Enum.map(redemptions, fn r -> if r.id == updated.id, do: updated, else: r end)
        update_cached_redemptions(broadcaster_id, redemptions)
        {:noreply, assign(socket, :redemptions, redemptions)}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, inspect(reason))}
    end
  end

  @impl true
  def handle_event(
        "cancel_redemption",
        %{"redemption-id" => redemption_id, "reward-id" => reward_id},
        %{assigns: %{scope: scope, broadcaster_id: broadcaster_id, redemptions: redemptions}} = socket
      ) do
    case Apis.twitch().update_redemption_status(scope, reward_id, redemption_id, :canceled) do
      {:ok, updated} ->
        redemptions = Enum.map(redemptions, fn r -> if r.id == updated.id, do: updated, else: r end)
        update_cached_redemptions(broadcaster_id, redemptions)
        {:noreply, assign(socket, :redemptions, redemptions)}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, inspect(reason))}
    end
  end

  defp schedule_next_duel_reminder(%{assigns: %{session: session, session_id: session_id}} = socket) do
    minutes = session.options["duel_reminder_minutes"]

    next_duel_at =
      if minutes do
        {:ok, job} = Collections.schedule_duel_reminder(session_id, minutes)
        job.scheduled_at
      end

    secs = next_duel_at && max(0, DateTime.diff(next_duel_at, DateTime.utc_now(), :second))
    assign(socket, next_duel_at: next_duel_at, duel_countdown_secs: secs)
  end

  defp play(nil, _scope, socket), do: {:noreply, socket}

  defp play(track, scope, socket) do
    case Apis.spotify().start_resume_playback(scope, track) do
      {:ok, _} -> {:noreply, socket}
      {:error, reason} -> {:noreply, put_flash(socket, :error, inspect(reason))}
    end
  end

  # ── View helpers ──────────────────────────────────────────────────────────

  @doc """
  Formats a number of seconds as `MM:SS`.
  """
  @spec format_countdown(integer() | nil) :: String.t() | nil
  def format_countdown(nil), do: nil

  def format_countdown(secs) do
    :io_lib.format("~2..0B:~2..0B", [div(secs, 60), rem(secs, 60)]) |> IO.iodata_to_binary()
  end

  @doc """
  Returns the CSS classes of a track decision badge.
  """
  @spec decision_class(atom()) :: String.t()
  def decision_class(:kept), do: "bg-green-600/20 text-green-400 border-green-500/30"
  def decision_class(:rejected), do: "bg-red-600/20 text-red-400 border-red-500/30"
  def decision_class(:skipped), do: "bg-gray-600/20 text-gray-400 border-gray-500/30"

  @doc """
  Returns the decision taken on a track, or `nil` when undecided.
  """
  @spec track_decision(CollectionSession.t(), String.t()) :: :kept | :rejected | :skipped | nil
  def track_decision(session, track_id) do
    cond do
      track_id in session.kept -> :kept
      track_id in session.rejected -> :rejected
      track_id in session.skipped -> :skipped
      true -> nil
    end
  end

  @doc """
  Returns the CSS width of one side of the vote bar.
  """
  @spec vote_bar_width(integer(), integer(), :a | :b) :: String.t()
  def vote_bar_width(0, 0, _side), do: "50%"
  def vote_bar_width(a, b, :a), do: "#{trunc(a / (a + b) * 100)}%"
  def vote_bar_width(a, b, :b), do: "#{trunc(b / (a + b) * 100)}%"
end
