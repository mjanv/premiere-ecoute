defmodule PremiereEcouteWeb.HomeLive do
  @moduledoc """
  Home page LiveView.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Agenda.Components, only: [browser_timezone: 1]
  import PremiereEcouteWeb.Home.Components
  import PremiereEcouteWeb.Sessions.Components.BacklogComponents, only: [pick_subtitle: 1, pick_title: 1, start_path: 1, today: 1]

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Collections
  alias PremiereEcoute.Collections.CollectionSession
  alias PremiereEcoute.Discography.LibraryPlaylist
  alias PremiereEcoute.Playlists
  alias PremiereEcoute.Podcasts
  alias PremiereEcoute.Radio
  alias PremiereEcoute.Sessions
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Wantlists
  alias PremiereEcoute.Wrapped
  alias PremiereEcouteCore.FeatureFlag

  embed_templates "home/*"

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      :timer.send_interval(30_000, self(), :refresh)
      PremiereEcoute.PubSub.subscribe(Wrapped.topic(socket.assigns.current_scope.user))
    end

    {:ok, assign(socket, :zone, browser_timezone(socket))}
  end

  @impl true
  def handle_params(_params, _url, %{assigns: %{current_scope: %{user: %{role: :viewer} = user}}} = socket) do
    current_user = User.preload(user)
    voted = if current_user.twitch, do: Sessions.viewer_voted_sessions(current_user.twitch.user_id), else: []
    my_sessions = Enum.take(voted, 3)
    news = news(current_user.channels)
    upcoming = Sessions.upcoming_sessions_from_followed(user)
    missed = missed(current_user)

    socket
    |> assign(:current_user, current_user)
    |> assign(:wrapped_recap, wrapped_recap(socket, user))
    |> assign(:my_sessions, my_sessions)
    |> assign(:scores, viewer_scores(current_user.twitch, my_sessions))
    |> assign(:discover, discover(user, voted ++ upcoming ++ missed))
    |> assign(:news, news)
    |> assign(:subscribed_playlist_ids, Playlists.subscribed_playlist_ids(user, open_playlists(news)))
    |> assign(:subscription_modal, nil)
    |> assign_viewer(current_user, upcoming, missed)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_params(_params, _url, %{assigns: %{current_scope: %{user: user}}} = socket) do
    socket
    |> assign(:current_user, User.preload(user))
    |> assign(:wrapped_recap, wrapped_recap(socket, user))
    |> assign(:wrapped_streamer_year, wrapped_streamer_year(user))
    |> assign(:radio?, FeatureFlag.enabled?(:radio, for: user))
    |> assign(:playlists?, FeatureFlag.enabled?(:playlists, for: user))
    |> assign(:collections?, FeatureFlag.enabled?(:collections, for: user))
    |> assign_streamer(user)
    |> then(fn socket -> {:noreply, socket} end)
  end

  # What changes while the page is open
  defp assign_streamer(socket, user) do
    current = Sessions.current_session(user)
    {live, ready} = if current && current.status == :active, do: {current, nil}, else: {nil, current}
    recent = Sessions.recent_sessions(user, 4)
    # During a session the first card is taken by it, and the last one goes with the others
    past = if live, do: Enum.take(recent, 3), else: Enum.drop(recent, 1)
    playlists = Playlists.all_for_user(user)
    suggestions = Playlists.latest_suggestions(user, NaiveDateTime.add(NaiveDateTime.utc_now(), -7, :day))
    year = Date.utc_today().year

    socket
    |> assign(:planned_pick, if(current, do: nil, else: planned_pick(user, socket.assigns.zone)))
    |> assign(live_session: live, ready_session: ready, last_session: List.first(recent), past_sessions: past)
    |> assign(:scores, session_scores(recent, "streamer_score"))
    |> assign(:chat_score, live && session_scores([live], "viewer_score")[live.id])
    |> assign(year: year, year_count: Sessions.count_stopped_sessions(user, year))
    |> assign(suggestions: suggestions, playlist_count: length(playlists), playlist_cover: playlist_cover(suggestions, playlists))
    |> assign(:collection, Collections.current_session(user))
    |> assign_radio(user)
  end

  # The first album planned today that was not listened to
  defp planned_pick(user, zone) do
    if Backlog.enabled?(user) do
      today = today(zone || Accounts.profile(user, [:timezone], "UTC"))
      user.id |> Backlog.planned_on(today) |> Enum.find(&(Backlog.state(&1) != :done))
    end
  end

  defp assign_radio(socket, user) do
    assign(socket, next_radio: Radio.next_in?(user.id), last_track: user.id |> Radio.last_tracks(1) |> List.first())
  end

  defp session_scores(sessions, key) do
    sessions
    |> Enum.map(& &1.id)
    |> Sessions.get_reports()
    |> Map.new(&{&1.session_id, &1.session_summary[key]})
  end

  defp playlist_cover({%{cover_url: url}, _count}, _playlists) when is_binary(url), do: url
  defp playlist_cover(_suggestions, playlists), do: Enum.find_value(playlists, & &1.cover_url)

  defp first_title(%ListeningSession{}, _last), do: gettext("Live")
  defp first_title(nil, %ListeningSession{}), do: gettext("Last")
  defp first_title(nil, nil), do: gettext("Hello")

  defp track_position(session) do
    with {position, total} <- ListeningSession.progress(session),
         do: gettext("Track %{position} of %{total}", position: position, total: total)
  end

  defp last_track(nil, _next_radio, _zone), do: nil
  defp last_track(track, nil, zone), do: gettext("Last track on %{day}", day: day(track.started_at, zone))
  defp last_track(track, _next_radio, _zone), do: line([track.name, track.artist])

  # What changes while the page is open. Without a live session, the first card goes to the last one the viewer missed
  defp assign_viewer(%{assigns: %{discover: discover, news: news}} = socket, user, upcoming, missed) do
    {live, soon} = Enum.split_with(upcoming, &(&1.status == :active))
    live = List.first(live)
    missed = List.first(missed)

    blocks =
      [missed: live && missed, soon: List.first(soon), discover: discover, news: List.first(news)]
      |> Enum.filter(fn {_block, content} -> content end)

    wantlisted? = missed && Wantlists.in_wantlist?(user.id, :album, missed.album_id)

    socket
    |> assign(live_session: live, first_missed: if(live, do: nil, else: missed), blocks: blocks)
    |> assign(:wantlisted_album_ids, if(wantlisted?, do: MapSet.new([missed.album_id]), else: MapSet.new()))
  end

  defp missed(%{twitch: nil}), do: []
  defp missed(user), do: Sessions.missed_sessions_from_followed(user, user.twitch.user_id, 5)

  defp viewer_scores(nil, _sessions), do: %{}
  defp viewer_scores(twitch, sessions), do: Sessions.viewer_averages(twitch.user_id, Enum.map(sessions, & &1.id))

  # An album other streamers listened to, another one each day, but not one the viewer voted on or the rest of the page may show
  defp discover(user, sessions) do
    known = MapSet.new(sessions, & &1.album_id)

    with true <- FeatureFlag.enabled?(:discography, for: user),
         [_ | _] = albums <- Enum.reject(Sessions.latest_albums(30), &MapSet.member?(known, &1.id)) do
      Enum.at(albums, Integer.mod(Date.to_gregorian_days(Date.utc_today()), length(albums)))
    else
      _ -> nil
    end
  end

  # The open playlists and the podcasts of the streamers a viewer follows, each with its streamer, last updated first
  defp news(streamers) do
    ids = Enum.map(streamers, & &1.id)
    by_id = Map.new(streamers, &{&1.id, &1})
    podcasts = ids |> Podcasts.published_shows_by_users() |> Map.values() |> List.flatten()

    (Playlists.list_open_for_subscriptions(ids) ++ podcasts)
    |> Enum.sort_by(&DateTime.to_unix(to_utc(&1.updated_at)), :desc)
    |> Enum.map(&{by_id[&1.user_id], &1})
  end

  defp to_utc(%NaiveDateTime{} = at), do: DateTime.from_naive!(at, "Etc/UTC")
  defp to_utc(at), do: at

  defp open_playlists(news), do: for({_streamer, %LibraryPlaylist{} = playlist} <- news, do: playlist)

  defp news_cover(%LibraryPlaylist{cover_url: url}), do: url
  defp news_cover(%Podcasts.Show{cover_key: nil}), do: nil
  defp news_cover(%Podcasts.Show{id: id}), do: ~p"/podcasts/shows/#{id}/cover"

  defp news_line(%LibraryPlaylist{}, streamer), do: gettext("Playlist by %{name}", name: streamer.username)
  defp news_line(%Podcasts.Show{}, streamer), do: gettext("Podcast by %{name}", name: streamer.username)

  defp live_line(session) do
    case ListeningSession.progress(session) do
      {position, total} ->
        gettext("%{name} is on track %{position} of %{total}", name: session.user.username, position: position, total: total)

      nil ->
        gettext("%{name} is listening to it", name: session.user.username)
    end
  end

  defp channel_url(%{twitch: %{username: username}}), do: "https://www.twitch.tv/#{username}"
  defp channel_url(user), do: ~p"/users/#{user.username}"

  # An admin can open the years of the streamers whatever the flags, but only sees theirs here with one of them on.
  defp wrapped_streamer_year(user) do
    if Enum.any?([:wrapped, :streamer_wrapped], &FeatureFlag.enabled?(&1, for: user)), do: Wrapped.promoted_streamer_year(user)
  end

  # Ensures the Wrapped of the user is being computed, then returns it when it is ready and still promoted.
  defp wrapped_recap(socket, user) do
    if FeatureFlag.enabled?(:wrapped, for: user) and connected?(socket), do: Wrapped.ensure_recap(user)

    promoted_recap(user)
  end

  defp promoted_recap(user) do
    if FeatureFlag.enabled?(:wrapped, for: user) do
      with %{} = recap <- Wrapped.available_recap(user), true <- Wrapped.promoted?(recap), do: recap
    end
  end

  @impl true
  def handle_info({:wrapped_computed, _recap}, %{assigns: %{current_scope: %{user: user}}} = socket) do
    {:noreply, assign(socket, :wrapped_recap, promoted_recap(user))}
  end

  def handle_info(:refresh, %{assigns: %{current_scope: %{user: %{role: :viewer}}}} = socket) do
    user = socket.assigns.current_user
    {:noreply, assign_viewer(socket, user, Sessions.upcoming_sessions_from_followed(user), missed(user))}
  end

  def handle_info(:refresh, %{assigns: %{current_scope: %{user: user}}} = socket) do
    {:noreply, assign_streamer(socket, user)}
  end

  @impl true
  def handle_event("open_subscription_modal", %{"playlist-id" => playlist_id}, socket) do
    case socket.assigns.news |> open_playlists() |> Enum.find(&(&1.id == playlist_id)) do
      nil ->
        {:noreply, socket}

      playlist ->
        viewer = socket.assigns.current_scope.user

        channels = %{
          email: Playlists.subscribed?(playlist, viewer, :email),
          notification: Playlists.subscribed?(playlist, viewer, :notification)
        }

        {:noreply, assign(socket, :subscription_modal, %{playlist: playlist, channels: channels})}
    end
  end

  @impl true
  def handle_event("close_subscription_modal", _params, socket) do
    {:noreply, assign(socket, :subscription_modal, nil)}
  end

  @impl true
  def handle_event("unsubscribe_all", _params, socket) do
    %{playlist: playlist, channels: channels} = socket.assigns.subscription_modal
    viewer = socket.assigns.current_scope.user

    results =
      channels
      |> Enum.filter(fn {_ch, subscribed} -> subscribed end)
      |> Enum.map(fn {ch, _} -> Playlists.unsubscribe(playlist, viewer, ch) end)

    if Enum.all?(results, &match?({:ok, _}, &1)) do
      subscribed_playlist_ids = MapSet.delete(socket.assigns.subscribed_playlist_ids, playlist.id)
      new_channels = Map.new(channels, fn {ch, _} -> {ch, false} end)

      {:noreply,
       socket
       |> assign(:subscription_modal, %{playlist: playlist, channels: new_channels})
       |> assign(:subscribed_playlist_ids, subscribed_playlist_ids)}
    else
      {:noreply, put_flash(socket, :error, gettext("Something went wrong. Please try again."))}
    end
  end

  @impl true
  def handle_event("subscribe_all", _params, socket) do
    %{playlist: playlist, channels: channels} = socket.assigns.subscription_modal
    viewer = socket.assigns.current_scope.user

    results =
      channels
      |> Enum.reject(fn {_ch, subscribed} -> subscribed end)
      |> Enum.map(fn {ch, _} -> Playlists.subscribe(playlist, viewer, ch) end)

    if Enum.all?(results, &match?({:ok, _}, &1)) do
      subscribed_playlist_ids = MapSet.put(socket.assigns.subscribed_playlist_ids, playlist.id)
      new_channels = Map.new(channels, fn {ch, _} -> {ch, true} end)

      {:noreply,
       socket
       |> assign(:subscription_modal, %{playlist: playlist, channels: new_channels})
       |> assign(:subscribed_playlist_ids, subscribed_playlist_ids)}
    else
      {:noreply, put_flash(socket, :error, gettext("Something went wrong. Please try again."))}
    end
  end

  @impl true
  def handle_event("toggle_subscription", %{"channel" => channel}, socket)
      when channel in ["email", "notification"] do
    %{playlist: playlist, channels: channels} = socket.assigns.subscription_modal
    viewer = socket.assigns.current_scope.user
    ch = String.to_existing_atom(channel)
    currently_subscribed = Map.get(channels, ch, false)

    result =
      if currently_subscribed do
        Playlists.unsubscribe(playlist, viewer, ch)
      else
        Playlists.subscribe(playlist, viewer, ch)
      end

    case result do
      {:ok, _} ->
        new_channels = Map.put(channels, ch, !currently_subscribed)
        any_subscribed = Enum.any?(new_channels, fn {_ch, v} -> v end)

        subscribed_playlist_ids =
          if any_subscribed do
            MapSet.put(socket.assigns.subscribed_playlist_ids, playlist.id)
          else
            MapSet.delete(socket.assigns.subscribed_playlist_ids, playlist.id)
          end

        {:noreply,
         socket
         |> assign(:subscription_modal, %{playlist: playlist, channels: new_channels})
         |> assign(:subscribed_playlist_ids, subscribed_playlist_ids)}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, gettext("Something went wrong. Please try again."))}
    end
  end

  @impl true
  def handle_event("start_radio", _params, %{assigns: %{current_scope: %{user: user}}} = socket) do
    case Radio.start_radio(user) do
      {:ok, _} -> {:noreply, assign_radio(socket, user)}
      _ -> {:noreply, put_flash(socket, :error, gettext("Failed to start radio"))}
    end
  end

  @impl true
  def handle_event("stop_radio", _params, %{assigns: %{current_scope: %{user: user}}} = socket) do
    case Radio.stop_radio(user) do
      {:ok, _} -> {:noreply, assign_radio(socket, user)}
      _ -> {:noreply, put_flash(socket, :error, gettext("Failed to stop radio"))}
    end
  end

  @impl true
  def handle_event("add_album_to_wantlist", %{"album-id" => album_id}, socket) do
    user = socket.assigns.current_scope.user

    case Wantlists.add_item(user.id, :album, String.to_integer(album_id)) do
      {:ok, _} ->
        wantlisted_album_ids = MapSet.put(socket.assigns[:wantlisted_album_ids] || MapSet.new(), String.to_integer(album_id))
        {:noreply, assign(socket, :wantlisted_album_ids, wantlisted_album_ids) |> put_flash(:info, gettext("Added to wantlist"))}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, gettext("Could not add to wantlist"))}
    end
  end

  @impl true
  def render(%{current_user: %{role: :viewer}} = assigns) do
    viewer(assigns)
  end

  def render(assigns) do
    streamer(assigns)
  end
end
