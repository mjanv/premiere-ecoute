defmodule PremiereEcouteWeb.Podcasts.Studio.ShowDashboardLive do
  @moduledoc """
  Streamer studio: a single show's control panel — episode list with publish/unpublish, download
  counts, the RSS feed URL (for directory submission), and show-level publish. Owner only.
  """

  use PremiereEcouteWeb, :live_view

  alias PremiereEcoute.Podcasts
  alias PremiereEcoute.Podcasts.Show
  alias PremiereEcoute.Podcasts.Workers.EpisodeIngestionWorker

  @impl true
  def mount(%{"id" => id}, _session, %{assigns: %{current_scope: scope}} = socket) do
    case Podcasts.get_show(id) do
      %Show{user_id: uid} = show when uid == scope.user.id ->
        if connected?(socket), do: PremiereEcoute.PubSub.subscribe(EpisodeIngestionWorker.topic(show.id))
        {:ok, load(socket, show)}

      _ ->
        {:ok, socket |> put_flash(:error, gettext("Show not found")) |> redirect(to: ~p"/studio/podcasts")}
    end
  end

  @impl true
  def handle_info({:episode_updated, _episode_id}, socket) do
    {:noreply, load(socket, socket.assigns.show)}
  end

  defp load(socket, show) do
    episodes = Podcasts.episodes_for_show(show)
    counts = Map.new(episodes, fn e -> {e.id, Podcasts.download_count(e)} end)

    assign(socket,
      show: show,
      episodes: episodes,
      counts: counts,
      stats: Podcasts.show_download_stats(show),
      last_30: Podcasts.show_downloads_last(show, 30),
      unique: Podcasts.unique_listeners(show)
    )
  end

  @impl true
  def handle_event("publish_show", _params, socket) do
    {:ok, show} = Podcasts.publish_show(socket.assigns.show)
    {:noreply, socket |> put_flash(:info, gettext("Show published")) |> load(show)}
  end

  @impl true
  def handle_event("unpublish_show", _params, socket) do
    {:ok, show} = Podcasts.unpublish_show(socket.assigns.show)
    {:noreply, socket |> put_flash(:info, gettext("Show unpublished")) |> load(show)}
  end

  @impl true
  def handle_event("publish_episode", %{"id" => id}, socket) do
    socket = with_episode(socket, id, &Podcasts.publish_episode/1, gettext("Episode published"))
    {:noreply, socket}
  end

  @impl true
  def handle_event("unpublish_episode", %{"id" => id}, socket) do
    socket = with_episode(socket, id, &Podcasts.unpublish_episode/1, gettext("Episode unpublished"))
    {:noreply, socket}
  end

  @impl true
  def handle_event("delete_episode", %{"id" => id}, socket) do
    socket = with_episode(socket, id, &Podcasts.delete_episode/1, gettext("Episode deleted"))
    {:noreply, socket}
  end

  defp with_episode(socket, id, fun, message) do
    episode = Enum.find(socket.assigns.episodes, &(to_string(&1.id) == id))

    case episode && fun.(episode) do
      {:ok, _} -> socket |> put_flash(:info, message) |> load(socket.assigns.show)
      _ -> put_flash(socket, :error, gettext("Action failed"))
    end
  end

  defp feed_url(show), do: url(~p"/podcasts/#{show.user.username}/#{show.slug}/feed.xml")

  defp public_url(show), do: ~p"/podcasts/#{show.user.username}/#{show.slug}"

  defp episode_url(show, episode),
    do: ~p"/podcasts/#{show.user.username}/#{show.slug}/episodes/#{episode.guid}"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} current_page="podcasts">
      <div class="synthwave-bg min-h-screen text-white">
        <div class="max-w-6xl mx-auto px-6 py-12">
          <.page_header title={@show.title} subtitle={@show.description} palette="leaf" lamps={false}>
            <:action :if={@show.published}>
              <.button navigate={public_url(@show)}>{gettext("View public page")}</.button>
            </:action>
            <:action>
              <.button navigate={~p"/studio/podcasts/#{@show.id}/edit"}>{gettext("Edit")}</.button>
            </:action>
            <:action>
              <.button navigate={~p"/studio/podcasts/#{@show.id}/episodes/new"} variant="pixel">
                <.icon name="hero-plus" class="w-4 h-4" /> {gettext("New episode")}
              </.button>
            </:action>
          </.page_header>

          <div class="grid grid-cols-2 sm:grid-cols-5 gap-3 mb-4">
            <div
              :for={
                {value, label} <- [
                  {@stats.total, gettext("Total downloads")},
                  {@unique, gettext("Unique listeners")},
                  {@last_30, gettext("Last 30 days")},
                  {@stats.feed, gettext("Podcast apps")},
                  {@stats.web, gettext("Website")}
                ]
              }
              class="board board-panel"
            >
              <div class="text-3xl font-extrabold">{value}</div>
              <div class="board-soft">{label}</div>
            </div>
          </div>

          <.board_panel class="mb-8">
            <div class="flex flex-wrap items-center justify-between gap-4">
              <div class="min-w-0">
                <b class="block">{gettext("RSS feed")}</b>
                <p class="board-soft">
                  {gettext("Submit this feed URL once to Apple Podcasts, Spotify, and other apps to distribute your show.")}
                </p>
                <code class="block mt-2 break-all">{feed_url(@show)}</code>
              </div>
              <.button :if={!@show.published} phx-click="publish_show" variant="primary">{gettext("Publish show")}</.button>
              <.button :if={@show.published} phx-click="unpublish_show">{gettext("Unpublish")}</.button>
            </div>
          </.board_panel>

          <%!-- 30-day downloads chart hidden until the source-split series is fixed. --%>

          <.empty_state :if={@episodes == []} palette="leaf" title={gettext("No episodes yet.")} />

          <.board_title :if={@episodes != []} title={gettext("Episodes")} count={length(@episodes)} />
          <.board_list :if={@episodes != []} palette="leaf">
            <.board_row
              :for={episode <- @episodes}
              id={"episode-#{episode.id}"}
              title={episode.title}
              subtitle={gettext("%{count} downloads", count: @counts[episode.id])}
              navigate={~p"/studio/podcasts/#{@show.id}/episodes/#{episode.id}/edit"}
            >
              <:fact>
                <.status_badge :if={episode.published_at} variant="success">{gettext("published")}</.status_badge>
                <.status_badge :if={!episode.published_at} variant="warning">{episode.status}</.status_badge>
              </:fact>
              <:tool>
                <.button
                  phx-click="delete_episode"
                  phx-value-id={episode.id}
                  data-confirm={gettext("Delete this episode?")}
                  variant="icon"
                  title={gettext("Delete")}
                  aria-label={gettext("Delete")}
                >
                  <.icon name="hero-trash" class="w-5 h-5" />
                </.button>
                <.button :if={episode.published_at} navigate={episode_url(@show, episode)} variant="ghost">
                  {gettext("listen")}
                </.button>
                <.button
                  :if={episode.status == :ready and is_nil(episode.published_at)}
                  phx-click="publish_episode"
                  phx-value-id={episode.id}
                  variant="primary"
                >
                  {gettext("Publish")}
                </.button>
                <.button :if={episode.published_at} phx-click="unpublish_episode" phx-value-id={episode.id}>
                  {gettext("Unpublish")}
                </.button>
              </:tool>
            </.board_row>
          </.board_list>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
