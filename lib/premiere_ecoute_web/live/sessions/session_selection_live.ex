defmodule PremiereEcouteWeb.Sessions.SessionSelectionLive do
  @moduledoc """
  Album/playlist/track selection LiveView for session creation.

  Provides interface to search Spotify albums or select user playlists asynchronously, configure vote options (0-10, 1-5, smash/pass), and create new listening sessions with selected content.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Sessions.Components.BacklogComponents, only: [pick_matches?: 2, timezone: 1, today: 1]
  import PremiereEcouteWeb.Sessions.Components.SessionSelectionComponents

  alias Phoenix.LiveView.AsyncResult
  alias PremiereEcoute.Apis.Players.PlaybackState
  alias PremiereEcoute.Discography.Services.EnrichClip
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.Backlog.Entry
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.ListeningSession.Commands.PrepareListeningSession

  @impl true
  def mount(params, _session, socket) do
    socket
    |> assign(:source_type, nil)
    |> assign(:search_form, to_form(%{"query" => ""}))
    |> assign(:search_albums, AsyncResult.ok([]))
    |> assign(:selected_album, AsyncResult.ok(nil))
    |> assign(:user_playlists, AsyncResult.ok([]))
    |> assign(:selected_playlist, AsyncResult.ok(nil))
    |> assign(:search_tracks, AsyncResult.ok([]))
    |> assign(:selected_track, AsyncResult.ok(nil))
    |> assign(:clip_search_form, to_form(%{"query" => ""}))
    |> assign(:search_clip_videos, AsyncResult.ok([]))
    |> assign(:selected_clip_video, AsyncResult.ok(nil))
    |> assign(:resolved_clip_single, AsyncResult.ok(nil))
    |> assign(:current_scope, socket.assigns[:current_scope] || %{})
    |> assign(:vote_options_preset, nil)
    |> assign(:vote_options_configured, false)
    |> assign(:backlog?, Backlog.enabled?(socket.assigns.current_scope.user))
    |> assign(:show_backlog, false)
    |> assign(:backlog_query, "")
    |> assign(:random_pick, nil)
    |> assign(:pick_spinning, false)
    |> assign(:free_session_name, "")
    |> assign(:free_vote_mode, nil)
    |> assign(:submitter_enabled, false)
    |> assign(:track_submitter, "")
    |> assign(:autostart, true)
    |> assign(:twitch_markers, false)
    |> assign(:spotify_commands_disabled, false)
    |> assign(:album_vote, false)
    |> assign(:interlude_skip, true)
    |> assign(:interlude_threshold_s, 45)
    |> assign(:pick_to_match, nil)
    |> assign(:today, socket |> timezone() |> today())
    |> assign_backlog()
    |> choose_pick(params["entry"])
    |> update_state()
    |> then(fn socket -> {:ok, socket} end)
  end

  defp assign_backlog(%{assigns: %{backlog?: false}} = socket), do: assign(socket, planned_today: [], backlog: [])

  # What can be listened to: what is planned today apart, then the rest, the next planned first
  defp assign_backlog(socket) do
    {planned_today, others} =
      socket
      |> get_user_id()
      |> Backlog.list_for_user()
      |> Enum.reject(&(Backlog.state(&1) == :done))
      |> Enum.split_with(&(&1.planned_on == socket.assigns.today))

    ready = Enum.filter(others, &(Backlog.state(&1) == :ready))

    assign(socket,
      planned_today: Enum.sort_by(planned_today, &{&1.position, &1.id}),
      backlog: Enum.sort_by(ready, &(&1.planned_on || ~D[9999-12-31]), Date)
    )
  end

  defp found(picks, query), do: Enum.filter(picks, &pick_matches?(&1, query))

  defp choose_pick(%{assigns: %{backlog?: false}} = socket, _id), do: socket

  # An entry without an album first asks which one it is
  defp choose_pick(%{assigns: %{planned_today: planned, backlog: backlog}} = socket, id) when is_binary(id) do
    with nil <- Enum.find(planned ++ backlog, &(to_string(&1.id) == id)),
         {number, ""} <- Integer.parse(id),
         {:ok, pick} <- Backlog.get_entry(get_user_id(socket), number) do
      choose(socket, pick)
    else
      %Entry{} = pick -> choose(socket, pick)
      _ -> socket
    end
  end

  defp choose_pick(socket, _id), do: socket

  defp choose(socket, %Entry{album_id: nil} = pick),
    do: assign(socket, source_type: "album", pick_to_match: pick, selected_album: AsyncResult.ok(nil))

  defp choose(socket, %Entry{album_id: album_id}) do
    socket
    |> assign(source_type: "album", pick_to_match: nil, selected_album: AsyncResult.loading())
    |> select_album(album_id)
  end

  defp select_album(socket, album_id),
    do: start_async(socket, :select, fn -> PremiereEcoute.Apis.spotify().get_album(album_id) end)

  @impl true
  def handle_event("search_albums", %{"query" => query}, socket) when byte_size(query) > 2 do
    socket
    |> assign(:search_albums, AsyncResult.loading())
    |> start_async(:search, fn -> PremiereEcoute.Apis.spotify().search_albums(query) end)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("search_albums", _params, socket) do
    # Clear search results when query is empty or too short
    socket
    |> assign(:search_albums, AsyncResult.ok([]))
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("clear_search_results", _params, socket) do
    socket
    |> assign(:search_albums, AsyncResult.ok([]))
    |> assign(:search_tracks, AsyncResult.ok([]))
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("fetch_currently_playing", _params, socket) do
    scope = socket.assigns.current_scope

    socket
    |> assign(:selected_track, AsyncResult.loading())
    |> start_async(:select_track, fn ->
      case PremiereEcoute.Apis.cache(:spotify).get_playback_state(scope, PlaybackState.default()) do
        {:ok, %PlaybackState{item: %{uri: "spotify:track:" <> track_id} = item}} when not is_nil(item) ->
          PremiereEcoute.Apis.spotify().get_single(track_id)

        _ ->
          {:error, :nothing_playing}
      end
    end)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("search_tracks", %{"query" => query}, socket) when byte_size(query) > 2 do
    socket
    |> assign(:search_tracks, AsyncResult.loading())
    |> start_async(:search_tracks, fn -> PremiereEcoute.Apis.spotify().search_any_track(query) end)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("search_tracks", _params, socket) do
    socket
    |> assign(:search_tracks, AsyncResult.ok([]))
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("select_track", %{"track_id" => track_id}, socket) do
    case socket.assigns.search_tracks do
      %{result: tracks} when is_list(tracks) ->
        case Enum.find(tracks, fn t -> Map.get(t.provider_ids, :spotify) == track_id end) do
          nil ->
            socket
            |> assign(:search_tracks, AsyncResult.ok([]))
            |> assign(:selected_track, AsyncResult.loading())
            |> start_async(:select_track, fn -> PremiereEcoute.Apis.spotify().get_single(track_id) end)

          track ->
            socket
            |> assign(:search_tracks, AsyncResult.ok([]))
            |> assign(:selected_track, AsyncResult.ok(track))
            |> update_state()
        end

      _ ->
        socket
        |> assign(:search_tracks, AsyncResult.ok([]))
        |> assign(:selected_track, AsyncResult.loading())
        |> start_async(:select_track, fn -> PremiereEcoute.Apis.spotify().get_single(track_id) end)
    end
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("search_clip_videos", %{"query" => query}, socket) when byte_size(query) > 2 do
    socket
    |> assign(:search_clip_videos, AsyncResult.loading())
    |> start_async(:search_clip_videos, fn -> PremiereEcoute.Apis.provider(:youtube).search_track_videos(query) end)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("search_clip_videos", _params, socket) do
    socket
    |> assign(:search_clip_videos, AsyncResult.ok([]))
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("select_clip_video", %{"video_id" => video_id}, socket) do
    case socket.assigns.search_clip_videos do
      %{result: videos} when is_list(videos) ->
        case Enum.find(videos, fn v -> v.id == video_id end) do
          nil ->
            socket
            |> assign(:search_clip_videos, AsyncResult.ok([]))

          video ->
            socket
            |> assign(:search_clip_videos, AsyncResult.ok([]))
            |> assign(:selected_clip_video, AsyncResult.ok(video))
            |> assign(:resolved_clip_single, AsyncResult.loading())
            |> start_async(:resolve_clip, fn -> EnrichClip.resolve_single(video.id) end)
            |> update_state()
        end

      _ ->
        socket
    end
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("choose_pick", %{"id" => id}, socket) do
    {:noreply, socket |> assign(:show_backlog, false) |> choose_pick(id) |> update_state()}
  end

  def handle_event("select_source", %{"source" => source}, socket) do
    socket
    |> assign(:pick_to_match, nil)
    |> assign(:source_type, source)
    # Clear previous searches
    |> assign(:search_albums, AsyncResult.ok([]))
    |> assign(:search_tracks, AsyncResult.ok([]))
    |> assign(:search_clip_videos, AsyncResult.ok([]))
    # Clear previous selection
    |> assign(:selected_album, AsyncResult.ok(nil))
    |> assign(:selected_playlist, AsyncResult.ok(nil))
    |> assign(:selected_track, AsyncResult.ok(nil))
    |> assign(:selected_clip_video, AsyncResult.ok(nil))
    |> assign(:resolved_clip_single, AsyncResult.ok(nil))
    # Reset search form
    |> assign(:search_form, to_form(%{"query" => ""}))
    |> assign(:clip_search_form, to_form(%{"query" => ""}))
    # Reset vote options state
    |> assign(:vote_options_preset, nil)
    |> assign(:vote_options_configured, false)
    |> assign(:free_vote_mode, nil)
    # Reset autostart and interlude to defaults
    |> assign(:autostart, true)
    |> assign(:twitch_markers, false)
    |> assign(:spotify_commands_disabled, false)
    |> assign(:album_vote, false)
    |> assign(:interlude_skip, true)
    |> assign(:interlude_threshold_s, 45)
    |> assign(:submitter_enabled, false)
    |> assign(:track_submitter, "")
    # Load playlists if playlist source is selected
    |> maybe_load_playlists(source)
    |> update_state()
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("select_album", %{"album_id" => album_id}, socket) do
    socket
    |> assign(:search_albums, AsyncResult.ok([]))
    |> assign(:pick_to_match, nil)
    |> assign(:selected_album, AsyncResult.loading())
    |> select_album(album_id)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("select_playlist", %{"playlist_id" => ""}, socket) do
    # Clear selection when empty value is selected
    socket
    |> assign(:selected_playlist, AsyncResult.ok(nil))
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("select_playlist", %{"playlist_id" => playlist_id}, socket) do
    # Find the library playlist from the loaded playlists
    case socket.assigns.user_playlists do
      %{result: playlists} when is_list(playlists) ->
        case Enum.find(playlists, fn p -> p.playlist_id == playlist_id end) do
          nil ->
            socket
            |> assign(:selected_playlist, AsyncResult.failed(socket.assigns.selected_playlist, {:error, "Playlist not found"}))
            |> put_flash(:error, "Playlist not found")
            |> then(fn socket -> {:noreply, socket} end)

          playlist ->
            socket
            |> assign(:selected_playlist, AsyncResult.ok(playlist))
            |> update_state()
            |> then(fn socket -> {:noreply, socket} end)
        end

      _ ->
        socket
        |> assign(:selected_playlist, AsyncResult.failed(socket.assigns.selected_playlist, {:error, "No playlists loaded"}))
        |> put_flash(:error, "Please select playlist source first")
        |> then(fn socket -> {:noreply, socket} end)
    end
  end

  def handle_event(
        "prepare_session",
        _params,
        %{assigns: %{selected_track: %{result: track}}} = socket
      )
      when not is_nil(track) do
    %PrepareListeningSession{
      source: :track,
      user_id: get_user_id(socket),
      track_id: Map.get(track.provider_ids, :spotify),
      vote_options: get_vote_options(socket.assigns),
      autostart: socket.assigns.autostart,
      twitch_markers: socket.assigns.twitch_markers,
      spotify_commands_disabled: socket.assigns.spotify_commands_disabled,
      submitter: submitter_value(socket.assigns)
    }
    |> PremiereEcoute.apply()
    |> case do
      {:ok, session, _} -> push_navigate(socket, to: ~p"/sessions/#{session.share_token}/dashboard")
      {:error, _} -> put_flash(socket, :error, "Cannot create the listening session")
    end
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event(
        "prepare_session",
        _params,
        %{assigns: %{selected_clip_video: %{result: video}, resolved_clip_single: %{result: single}}} = socket
      )
      when not is_nil(video) and not is_nil(single) do
    %PrepareListeningSession{
      source: :clip,
      user_id: get_user_id(socket),
      youtube_video_id: video.id,
      vote_options: get_vote_options(socket.assigns),
      autostart: socket.assigns.autostart,
      twitch_markers: socket.assigns.twitch_markers
    }
    |> PremiereEcoute.apply()
    |> case do
      {:ok, session, _} -> push_navigate(socket, to: ~p"/sessions/#{session.share_token}/dashboard")
      {:error, _} -> put_flash(socket, :error, "Cannot create the listening session")
    end
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("prepare_session", _params, %{assigns: %{source_type: "free"}} = socket) do
    %PrepareListeningSession{
      source: :free,
      user_id: get_user_id(socket),
      name: socket.assigns.free_session_name,
      vote_options: get_vote_options(socket.assigns),
      vote_mode: String.to_existing_atom(socket.assigns.free_vote_mode),
      autostart: socket.assigns.autostart,
      twitch_markers: socket.assigns.twitch_markers,
      spotify_commands_disabled: socket.assigns.spotify_commands_disabled
    }
    |> PremiereEcoute.apply()
    |> case do
      {:ok, session, _} -> push_navigate(socket, to: ~p"/sessions/#{session.share_token}/dashboard")
      {:error, _} -> put_flash(socket, :error, gettext("Cannot create the listening session"))
    end
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("prepare_session", _params, %{assigns: %{selected_album: nil, selected_playlist: %{result: nil}}} = socket) do
    {:noreply, put_flash(socket, :error, "Please select an album or playlist first")}
  end

  def handle_event("vote_options_preset_change", %{"preset" => preset}, socket) do
    case preset do
      "" ->
        # Handle empty selection - don't mark as configured
        socket
        |> assign(:vote_options_preset, nil)
        |> assign(:vote_options_configured, false)
        |> update_state()
        |> then(fn socket -> {:noreply, socket} end)

      _ ->
        opts = get_vote_options(%{vote_options_preset: preset})
        # Reset poll vote_mode if switching to >5 options (poll no longer allowed)
        free_vote_mode =
          if socket.assigns.free_vote_mode == "poll" && length(opts) > 5, do: nil, else: socket.assigns.free_vote_mode

        socket
        |> assign(:vote_options_preset, preset)
        |> assign(:vote_options_configured, true)
        |> assign(:free_vote_mode, free_vote_mode)
        |> update_state()
        |> then(fn socket -> {:noreply, socket} end)
    end
  end

  def handle_event(
        "prepare_session",
        _params,
        %{assigns: %{selected_album: %{result: album}}} = socket
      )
      when not is_nil(album) do
    vote_options = get_vote_options(socket.assigns)

    %PrepareListeningSession{
      source: :album,
      user_id: get_user_id(socket),
      album_id: Map.get(album.provider_ids, :spotify),
      vote_options: vote_options,
      autostart: socket.assigns.autostart,
      twitch_markers: socket.assigns.twitch_markers,
      spotify_commands_disabled: socket.assigns.spotify_commands_disabled,
      interlude_threshold_ms: interlude_threshold_ms(socket.assigns),
      vote_scope: if(socket.assigns.album_vote, do: :album, else: :track)
    }
    |> PremiereEcoute.apply()
    |> case do
      {:ok, session, _} -> push_navigate(socket, to: ~p"/sessions/#{session.share_token}/dashboard")
      {:error, _} -> put_flash(socket, :error, "Cannot create the listening session")
    end
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event(
        "prepare_session",
        _params,
        %{assigns: %{selected_playlist: %{result: playlist}}} = socket
      )
      when not is_nil(playlist) do
    %PrepareListeningSession{
      source: :playlist,
      user_id: get_user_id(socket),
      playlist_id: playlist.playlist_id,
      vote_options: get_vote_options(socket.assigns),
      autostart: socket.assigns.autostart,
      twitch_markers: socket.assigns.twitch_markers,
      spotify_commands_disabled: socket.assigns.spotify_commands_disabled,
      interlude_threshold_ms: interlude_threshold_ms(socket.assigns)
    }
    |> PremiereEcoute.apply()
    |> case do
      {:ok, session, _} -> push_navigate(socket, to: ~p"/sessions/#{session.share_token}/dashboard")
      {:error, _} -> put_flash(socket, :error, "Cannot create the listening session")
    end
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("update_free_session_name", %{"name" => name}, socket) do
    {:noreply, socket |> assign(:free_session_name, name) |> update_state()}
  end

  def handle_event("select_free_vote_mode", %{"mode" => mode}, socket) do
    {:noreply, socket |> assign(:free_vote_mode, mode) |> update_state()}
  end

  def handle_event("toggle_twitch_markers", _params, socket) do
    {:noreply, socket |> assign(:twitch_markers, !socket.assigns.twitch_markers)}
  end

  def handle_event("toggle_autostart", _params, socket) do
    {:noreply, socket |> assign(:autostart, !socket.assigns.autostart)}
  end

  def handle_event("toggle_spotify_commands_disabled", _params, socket) do
    {:noreply, socket |> assign(:spotify_commands_disabled, !socket.assigns.spotify_commands_disabled)}
  end

  def handle_event("toggle_album_vote", _params, socket) do
    {:noreply, socket |> assign(:album_vote, !socket.assigns.album_vote)}
  end

  def handle_event("set_interlude", params, socket) do
    enabled = Map.has_key?(params, "enabled")

    threshold_s =
      case Integer.parse(params["threshold"] || "") do
        {s, ""} when s > 0 -> s
        _ -> socket.assigns.interlude_threshold_s
      end

    {:noreply, socket |> assign(:interlude_skip, enabled) |> assign(:interlude_threshold_s, threshold_s)}
  end

  def handle_event("set_submitter", params, socket) do
    enabled = Map.has_key?(params, "enabled")
    submitter = Map.get(params, "submitter", socket.assigns.track_submitter)

    {:noreply, socket |> assign(:submitter_enabled, enabled) |> assign(:track_submitter, submitter)}
  end

  def handle_event("open_backlog", _params, socket) do
    socket
    |> assign_backlog()
    |> assign(show_backlog: true, backlog_query: "", random_pick: nil, pick_spinning: false)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("close_backlog", _params, socket), do: {:noreply, assign(socket, :show_backlog, false)}
  def handle_event("search_backlog", %{"query" => query}, socket), do: {:noreply, assign(socket, :backlog_query, query)}

  def handle_event("spin_wheel", _params, socket) do
    user_id = get_user_id(socket)

    socket
    |> assign(:pick_spinning, true)
    |> assign(:random_pick, nil)
    |> start_async(:spin_wheel, fn ->
      Process.sleep(2000)
      Backlog.random_entry(user_id)
    end)
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_info({:pick_linked, pick}, socket), do: {:noreply, socket |> assign_backlog() |> choose(pick) |> update_state()}

  @impl true
  def handle_async(:search, {:ok, result}, %{assigns: assigns} = socket) do
    case result do
      {:ok, albums} ->
        socket
        |> assign(:search_albums, AsyncResult.ok(albums))

      {:error, reason} ->
        socket
        |> assign(:search_albums, AsyncResult.failed(assigns.search_albums, {:error, reason}))
        |> put_flash(:error, "Search failed. Please try again.")
    end
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:search, {:exit, reason}, %{assigns: assigns} = socket) do
    socket
    |> assign(:search_albums, AsyncResult.failed(assigns.search_albums, {:error, reason}))
    |> put_flash(:error, "Search failed. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:select, {:ok, {:ok, album}}, socket) do
    socket
    |> assign(:selected_album, AsyncResult.ok(album))
    |> update_state()
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:select, {:ok, {:error, reason}}, %{assigns: assigns} = socket) do
    socket
    |> assign(:selected_album, AsyncResult.failed(assigns.selected_album, {:error, reason}))
    |> put_flash(:error, "Selection failed. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:select, {:exit, reason}, %{assigns: assigns} = socket) do
    socket
    |> assign(:selected_album, AsyncResult.failed(assigns.selected_album, {:error, reason}))
    |> put_flash(:error, "Selection failed. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:search_tracks, {:ok, {:ok, tracks}}, socket) do
    socket
    |> assign(:search_tracks, AsyncResult.ok(tracks))
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:search_tracks, {:ok, {:error, reason}}, %{assigns: assigns} = socket) do
    socket
    |> assign(:search_tracks, AsyncResult.failed(assigns.search_tracks, {:error, reason}))
    |> put_flash(:error, "Track search failed. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:search_tracks, {:exit, reason}, %{assigns: assigns} = socket) do
    socket
    |> assign(:search_tracks, AsyncResult.failed(assigns.search_tracks, {:error, reason}))
    |> put_flash(:error, "Track search failed. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:select_track, {:ok, {:ok, track}}, socket) do
    socket
    |> assign(:selected_track, AsyncResult.ok(track))
    |> update_state()
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:select_track, {:ok, {:error, :nothing_playing}}, socket) do
    socket
    |> assign(:selected_track, AsyncResult.ok(nil))
    |> put_flash(:info, gettext("No track currently playing on Spotify."))
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:select_track, {:ok, {:error, reason}}, %{assigns: assigns} = socket) do
    socket
    |> assign(:selected_track, AsyncResult.failed(assigns.selected_track, {:error, reason}))
    |> put_flash(:error, "Track selection failed. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:select_track, {:exit, reason}, %{assigns: assigns} = socket) do
    socket
    |> assign(:selected_track, AsyncResult.failed(assigns.selected_track, {:error, reason}))
    |> put_flash(:error, "Track selection failed. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:search_clip_videos, {:ok, {:ok, videos}}, socket) do
    socket
    |> assign(:search_clip_videos, AsyncResult.ok(videos))
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:search_clip_videos, {:ok, {:error, reason}}, %{assigns: assigns} = socket) do
    socket
    |> assign(:search_clip_videos, AsyncResult.failed(assigns.search_clip_videos, {:error, reason}))
    |> put_flash(:error, "Video search failed. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:resolve_clip, {:ok, {:ok, single, _thumbnail_url}}, socket) do
    socket
    |> assign(:resolved_clip_single, AsyncResult.ok(single))
    |> update_state()
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:resolve_clip, {:ok, {:error, :no_match}}, %{assigns: assigns} = socket) do
    socket
    |> assign(:resolved_clip_single, AsyncResult.failed(assigns.resolved_clip_single, {:error, :no_match}))
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:resolve_clip, {:ok, {:error, reason}}, %{assigns: assigns} = socket) do
    socket
    |> assign(:resolved_clip_single, AsyncResult.failed(assigns.resolved_clip_single, {:error, reason}))
    |> put_flash(:error, "Could not verify this video against Spotify. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:resolve_clip, {:exit, reason}, %{assigns: assigns} = socket) do
    socket
    |> assign(:resolved_clip_single, AsyncResult.failed(assigns.resolved_clip_single, {:error, reason}))
    |> put_flash(:error, "Could not verify this video against Spotify. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:search_clip_videos, {:exit, reason}, %{assigns: assigns} = socket) do
    socket
    |> assign(:search_clip_videos, AsyncResult.failed(assigns.search_clip_videos, {:error, reason}))
    |> put_flash(:error, "Video search failed. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:load_playlists, {:ok, {:ok, playlists}}, socket) do
    socket
    |> assign(:user_playlists, AsyncResult.ok(playlists))
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:load_playlists, {:ok, {:error, reason}}, %{assigns: assigns} = socket) do
    socket
    |> assign(:user_playlists, AsyncResult.failed(assigns.user_playlists, {:error, reason}))
    |> put_flash(:error, "Failed to load playlists. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:load_playlists, {:exit, reason}, %{assigns: assigns} = socket) do
    socket
    |> assign(:user_playlists, AsyncResult.failed(assigns.user_playlists, {:error, reason}))
    |> put_flash(:error, "Failed to load playlists. Please try again.")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:spin_wheel, {:ok, nil}, socket) do
    socket
    |> assign(:pick_spinning, false)
    |> assign(:random_pick, nil)
    |> put_flash(:info, gettext("No albums in the pick list yet!"))
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:spin_wheel, {:ok, pick}, socket) do
    socket
    |> assign(:pick_spinning, false)
    |> assign(:random_pick, pick)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_async(:spin_wheel, {:exit, _reason}, socket) do
    socket
    |> assign(:pick_spinning, false)
    |> put_flash(:error, gettext("Spin failed. Please try again."))
    |> then(fn socket -> {:noreply, socket} end)
  end

  @doc "Returns vote options list based on preset configuration."
  @spec get_vote_options(map()) :: [String.t()]
  def get_vote_options(%{vote_options_preset: preset}), do: ListeningSession.vote_options(preset)
  def get_vote_options(_), do: []

  defp get_user_id(socket) do
    case socket.assigns.current_scope do
      %{user: %{id: user_id}} -> user_id
      _ -> nil
    end
  end

  defp submitter_value(%{submitter_enabled: true, track_submitter: ""}), do: nil
  defp submitter_value(%{submitter_enabled: true, track_submitter: submitter}), do: submitter
  defp submitter_value(_assigns), do: nil

  defp maybe_load_playlists(socket, "playlist") do
    case socket.assigns.current_scope do
      %{user: user} ->
        socket
        |> assign(:user_playlists, AsyncResult.loading())
        |> start_async(:load_playlists, fn -> {:ok, PremiereEcoute.Playlists.all_for_user(user)} end)

      _ ->
        socket
        |> assign(:user_playlists, AsyncResult.failed(socket.assigns.user_playlists, {:error, "No authentication"}))
        |> put_flash(:error, "Please authenticate to view your playlists")
    end
  end

  defp maybe_load_playlists(socket, _), do: socket

  defp interlude_threshold_ms(%{interlude_skip: true, interlude_threshold_s: s}), do: s * 1000
  defp interlude_threshold_ms(_), do: nil

  defp update_state(socket) do
    %{
      source_type: source_type,
      selected_album: selected_album,
      selected_playlist: selected_playlist,
      selected_track: selected_track,
      selected_clip_video: selected_clip_video,
      resolved_clip_single: resolved_clip_single,
      free_session_name: free_session_name,
      vote_options_configured: vote_options_configured,
      free_vote_mode: free_vote_mode
    } = socket.assigns

    content_selected =
      (source_type == "album" && selected_album.ok? && selected_album.result) ||
        (source_type == "playlist" && selected_playlist.ok? && selected_playlist.result) ||
        (source_type == "track" && selected_track.ok? && selected_track.result) ||
        (source_type == "clip" && selected_clip_video.ok? && selected_clip_video.result && resolved_clip_single.ok? &&
           resolved_clip_single.result) ||
        (source_type == "free" && free_session_name != "")

    step =
      cond do
        content_selected && vote_options_configured && (source_type != "free" || free_vote_mode != nil) -> "4"
        content_selected -> "3"
        source_type -> "2"
        true -> "1"
      end

    socket
    |> assign(:content_selected, content_selected)
    |> assign(:step, step)
  end
end
