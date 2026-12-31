defmodule PremiereEcouteWeb.Playlists.PlaylistLive do
  @moduledoc """
  Individual playlist detail and management LiveView.

  Displays playlist tracks with provider integration (Spotify/Deezer), advanced filtering by search query, date, duplicates and submission count, bulk track selection and deletion, and playlist removal from library.
  """

  use PremiereEcouteWeb, :live_view

  alias PremiereEcoute.Apis
  alias PremiereEcoute.Automations
  alias PremiereEcoute.Discography
  alias PremiereEcoute.Discography.LibraryPlaylist
  alias PremiereEcoute.Playlists
  alias PremiereEcoute.Playlists.LibraryPlaylist.Submission

  @impl true
  def mount(%{"id" => playlist_id}, _session, socket) do
    current_user = socket.assigns.current_scope && socket.assigns.current_scope.user
    library_playlist = LibraryPlaylist.get_by(user_id: current_user.id, playlist_id: playlist_id)
    library_playlist = if library_playlist, do: ensure_metadata(library_playlist), else: nil

    socket =
      socket
      |> assign(:playlist_id, playlist_id)
      |> assign(:library_playlist, library_playlist)
      |> assign(:playlist, nil)
      |> assign(:loading, true)
      |> assign(:error, nil)
      |> assign(:search_query, "")
      |> assign(:date_filter, "all")
      |> assign(:duplicate_filter, "all")
      |> assign(:submission_filter, "all")
      |> assign(:filtered_tracks, [])
      |> assign(:selected_tracks, MapSet.new())
      |> assign(:select_all, false)
      |> assign(:deleting_tracks, false)
      |> assign(:submitters, %{})
      |> assign(:automations, [])
      |> assign(:show_automations_modal, false)
      |> assign(:show_notify_modal, false)

    if library_playlist do
      user = socket.assigns.current_scope.user
      automations = Automations.list_for_playlist(user, playlist_id)
      submission_url = url(~p"/playlists/#{playlist_id}/submit")
      send(self(), :fetch_playlist_data)

      subscriber_count = Playlists.subscriber_count(library_playlist)

      {:ok,
       socket
       |> assign(:automations, automations)
       |> assign(:counts_per_channel, %{})
       |> assign(:submission_url, submission_url)
       |> assign(:subscriber_count, subscriber_count)}
    else
      {:ok, assign(socket, :error, gettext("Playlist not found in your library"))}
    end
  end

  @impl true
  def handle_params(_params, _url, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("show_automations_modal", _params, socket) do
    {:noreply, assign(socket, :show_automations_modal, true)}
  end

  @impl true
  def handle_event("hide_automations_modal", _params, socket) do
    {:noreply, assign(socket, :show_automations_modal, false)}
  end

  @impl true
  def handle_event("refresh_playlist", _params, socket) do
    send(self(), :fetch_playlist_data)
    {:noreply, assign(socket, :loading, true)}
  end

  @impl true
  def handle_event("search", %{"search" => %{"query" => query}}, socket) do
    socket
    |> assign(:search_query, query)
    |> apply_filters()
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_event("filter_by_date", %{"date_filter" => date_filter}, socket) do
    socket
    |> assign(:date_filter, date_filter)
    |> apply_filters()
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_event("filter_duplicates", %{"duplicate_filter" => duplicate_filter}, socket) do
    socket
    |> assign(:duplicate_filter, duplicate_filter)
    |> apply_filters()
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_event("filter_submissions", %{"submission_filter" => submission_filter}, socket) do
    socket
    |> assign(:submission_filter, submission_filter)
    |> apply_filters()
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_event("clear_filters", _params, socket) do
    socket
    |> assign(:search_query, "")
    |> assign(:date_filter, "all")
    |> assign(:duplicate_filter, "all")
    |> assign(:submission_filter, "all")
    |> apply_filters()
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_event("toggle_track_selection", %{"track_id" => track_id}, socket) do
    selected_tracks = socket.assigns.selected_tracks

    new_selected_tracks =
      if MapSet.member?(selected_tracks, track_id) do
        MapSet.delete(selected_tracks, track_id)
      else
        MapSet.put(selected_tracks, track_id)
      end

    # Update select all state based on current selection
    current_track_ids = get_current_track_ids(socket)
    select_all = MapSet.equal?(new_selected_tracks, MapSet.new(current_track_ids))

    socket
    |> assign(:selected_tracks, new_selected_tracks)
    |> assign(:select_all, select_all)
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_event("toggle_select_all", _params, socket) do
    current_track_ids = get_current_track_ids(socket)

    {new_selected_tracks, new_select_all} =
      if socket.assigns.select_all do
        # Deselect all current tracks
        {MapSet.difference(socket.assigns.selected_tracks, MapSet.new(current_track_ids)), false}
      else
        # Select all current tracks
        {MapSet.union(socket.assigns.selected_tracks, MapSet.new(current_track_ids)), true}
      end

    socket
    |> assign(:selected_tracks, new_selected_tracks)
    |> assign(:select_all, new_select_all)
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_event("delete_selected_tracks", _params, socket) do
    selected_tracks = socket.assigns.selected_tracks

    if MapSet.size(selected_tracks) == 0 do
      {:noreply, put_flash(socket, :error, gettext("No tracks selected"))}
    else
      socket
      |> assign(:deleting_tracks, true)
      |> then(fn socket ->
        send(self(), {:delete_tracks, MapSet.to_list(selected_tracks)})
        {:noreply, socket}
      end)
    end
  end

  @impl true
  def handle_event("clear_selection", _params, socket) do
    socket
    |> assign(:selected_tracks, MapSet.new())
    |> assign(:select_all, false)
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_event("toggle_subscriptions_open", _params, socket) do
    toggle_option(socket, "subscriptions_open")
  end

  @impl true
  def handle_event("show_notify_modal", _params, socket) do
    counts = Playlists.counts_per_channel(socket.assigns.library_playlist)
    {:noreply, socket |> assign(:show_notify_modal, true) |> assign(:counts_per_channel, counts)}
  end

  @impl true
  def handle_event("hide_notify_modal", _params, socket) do
    {:noreply, assign(socket, :show_notify_modal, false)}
  end

  @impl true
  def handle_event("notify_subscribers", _params, socket) do
    {:ok, count} = Playlists.notify_subscribers(socket.assigns.library_playlist)

    flash =
      if count == 0 do
        {:info, gettext("No subscribers to notify.")}
      else
        {:success, ngettext("Notified %{n} subscriber.", "Notified %{n} subscribers.", count, n: count)}
      end

    {:noreply,
     socket
     |> assign(:show_notify_modal, false)
     |> put_flash(elem(flash, 0), elem(flash, 1))}
  end

  @impl true
  def handle_event("toggle_submission_page", _params, socket) do
    toggle_option(socket, "submission_page_enabled")
  end

  @impl true
  def handle_event("toggle_submissions_open", _params, socket) do
    toggle_option(socket, "submissions_open")
  end

  @impl true
  def handle_event("toggle_show_tracks", _params, socket) do
    toggle_option(socket, "show_tracks_to_viewers")
  end

  @impl true
  def handle_event("set_submission_limit", %{"limit" => raw}, socket) do
    case Integer.parse(raw) do
      {n, ""} when n >= 1 and n <= 20 ->
        case LibraryPlaylist.update_submission_options(socket.assigns.library_playlist, %{"submission_limit" => n}) do
          {:ok, updated} -> {:noreply, assign(socket, :library_playlist, updated)}
          {:error, _} -> {:noreply, put_flash(socket, :error, gettext("Failed to update setting"))}
        end

      _ ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_event("enrich_discography", _params, socket) do
    flash =
      case Discography.sync_playlist(socket.assigns.library_playlist) do
        {:ok, :unchanged} ->
          {:info, gettext("Discography up to date — playlist unchanged since last run.")}

        {:ok, %{new_artists: new, skipped_albums: skipped}} ->
          {:success,
           gettext("Discography enriched — %{new} new artists scheduled, %{skipped} albums already known.",
             new: new,
             skipped: skipped
           )}

        {:error, reason} ->
          {:error, gettext("Enrichment failed: %{reason}", reason: inspect(reason))}
      end

    {:noreply, put_flash(socket, elem(flash, 0), elem(flash, 1))}
  end

  @impl true
  def handle_event("remove_from_library", _params, socket) do
    case socket.assigns.library_playlist do
      nil ->
        {:noreply, put_flash(socket, :error, gettext("Playlist not found"))}

      library_playlist ->
        case LibraryPlaylist.delete(socket.assigns.current_scope.user, library_playlist) do
          {:ok, _} ->
            socket
            |> put_flash(:success, gettext("Playlist removed from your library"))
            |> push_navigate(to: ~p"/playlists")

          {:error, _} ->
            socket
            |> put_flash(:error, gettext("Failed to remove playlist"))
        end
        |> then(fn socket -> {:noreply, socket} end)
    end
  end

  @impl true
  def handle_event("open_in_provider", _params, socket) do
    case socket.assigns.library_playlist do
      nil ->
        {:noreply, socket}

      library_playlist ->
        url =
          case library_playlist.provider do
            :spotify -> "https://open.spotify.com/playlist/#{library_playlist.playlist_id}"
            :deezer -> "https://www.deezer.com/playlist/#{library_playlist.playlist_id}"
          end

        {:noreply, redirect(socket, external: url)}
    end
  end

  @impl true
  def handle_info(:fetch_playlist_data, %{assigns: %{library_playlist: library_playlist}} = socket) do
    case Apis.provider(library_playlist.provider).get_playlist(library_playlist.playlist_id) do
      {:ok, playlist} ->
        submitters = Submission.submitters_map(library_playlist)

        tracks =
          Enum.map(playlist.tracks, fn track ->
            case Map.get(submitters, track.track_id) do
              nil -> track
              %{username: username} -> %{track | user_id: username}
            end
          end)

        socket
        |> assign(:playlist, %{playlist | tracks: tracks})
        |> assign(:submitters, submitters)
        |> assign(:loading, false)
        |> assign(:error, nil)
        |> apply_filters()

      {:error, _} ->
        socket
        |> assign(:loading, false)
        |> assign(:error, gettext("Failed to load playlist data"))
    end
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_info({:delete_tracks, track_ids}, %{assigns: assigns} = socket) do
    case delete_tracks_from_playlist(assigns.library_playlist, assigns.current_scope, track_ids) do
      {:ok, _} ->
        socket
        |> assign(:deleting_tracks, false)
        |> assign(:selected_tracks, MapSet.new())
        |> assign(:select_all, false)
        |> put_flash(:success, gettext("%{count} tracks removed from playlist", count: length(track_ids)))
        |> then(fn socket ->
          # Refresh playlist data
          send(self(), :fetch_playlist_data)
          socket
        end)

      {:error, _} ->
        socket
        |> assign(:deleting_tracks, false)
        |> put_flash(:error, gettext("Failed to delete tracks from playlist"))
    end
    |> then(fn socket -> {:noreply, socket} end)
  end

  defp total_duration(tracks) do
    tracks
    |> Enum.map(&(&1.duration_ms || 0))
    |> Enum.sum()
    |> PremiereEcouteCore.Duration.duration()
  end

  defp apply_filters(%{assigns: assigns} = socket) do
    tracks = (assigns.playlist && assigns.playlist.tracks) || []

    filtered_tracks =
      tracks
      |> PremiereEcouteCore.Search.filter(assigns.search_query, [:name, :artist, :user_id])
      |> filter_by_date(assigns.date_filter)
      |> filter_duplicates(assigns.duplicate_filter)
      |> filter_submissions(assigns.submission_filter)

    # Clear selection when filters change to avoid confusion
    socket
    |> assign(:filtered_tracks, filtered_tracks)
    |> assign(:selected_tracks, MapSet.new())
    |> assign(:select_all, false)
  end

  defp filter_by_date(tracks, "all"), do: tracks

  defp filter_by_date(tracks, date_filter) do
    cutoff_date =
      case date_filter do
        "week" -> Date.add(Date.utc_today(), -7)
        _ -> nil
      end

    if cutoff_date do
      Enum.filter(tracks, fn track ->
        case track.release_date do
          %Date{} = release_date -> Date.compare(release_date, cutoff_date) == :lt
          _ -> false
        end
      end)
    else
      tracks
    end
  end

  defp filter_duplicates(tracks, "all"), do: tracks

  defp filter_duplicates(tracks, "only") do
    frequencies = Enum.frequencies_by(tracks, & &1.name)
    Enum.filter(tracks, fn track -> Map.get(frequencies, track.name, 0) > 1 end)
  end

  defp filter_submissions(tracks, "all"), do: tracks

  defp filter_submissions(tracks, "multiple") do
    frequencies = Enum.frequencies_by(tracks, & &1.user_id)

    tracks
    |> Enum.filter(fn track -> Map.get(frequencies, track.user_id, 0) > 3 end)
    |> Enum.sort_by(& &1.user_id)
  end

  defp get_current_track_ids(socket) do
    tracks =
      if socket.assigns.search_query != "" || socket.assigns.date_filter != "all" ||
           socket.assigns.duplicate_filter != "all" || socket.assigns.submission_filter != "all" do
        socket.assigns.filtered_tracks || []
      else
        (socket.assigns.playlist && socket.assigns.playlist.tracks) || []
      end

    Enum.map(tracks, & &1.track_id)
  end

  defp delete_tracks_from_playlist(%{provider: :spotify, playlist_id: playlist_id}, scope, track_ids) do
    Apis.spotify().remove_playlist_items(scope, playlist_id, Enum.map(track_ids, &%{track_id: &1}))
  end

  defp delete_tracks_from_playlist(_, _, _), do: {:error, :unsupported_provider}

  defp toggle_option(socket, key) do
    playlist = socket.assigns.library_playlist
    current = (playlist.metadata || %{})[key] == true

    case LibraryPlaylist.update_submission_options(playlist, %{key => !current}) do
      {:ok, updated} ->
        {:noreply, assign(socket, :library_playlist, updated)}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, gettext("Failed to update setting"))}
    end
  end

  defp ensure_metadata(%LibraryPlaylist{metadata: nil} = p), do: %{p | metadata: %{}}
  defp ensure_metadata(p), do: p

  defp filtered?(%{search_query: q, date_filter: date, duplicate_filter: duplicate, submission_filter: submission}),
    do: q != "" or {date, duplicate, submission} != {"all", "all", "all"}

  defp summary(playlist) do
    tracks = playlist.tracks || []

    Enum.join(
      [
        playlist.owner_name || gettext("Unknown"),
        "#{length(tracks)} #{ngettext("track", "tracks", length(tracks))}",
        total_duration(tracks),
        if(playlist.public, do: gettext("Public"), else: gettext("Private"))
      ],
      " · "
    )
  end
end
