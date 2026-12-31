defmodule PremiereEcouteWeb.Podcasts.ShowLive do
  @moduledoc """
  Public podcast show page: show metadata, a link to the RSS feed, and an in-page player per
  episode. The player points at the tracking redirect with `source=web` so website listens are
  counted alongside podcast-app downloads.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Podcasts.Components

  alias PremiereEcoute.Podcasts

  @impl true
  def mount(%{"username" => username, "show_slug" => slug}, _session, socket) do
    socket =
      case Podcasts.get_published_show(username, slug) do
        nil ->
          assign(socket, username: username, show: nil, episodes: [])

        show ->
          assign(socket, username: username, show: show, episodes: Podcasts.feed_episodes(show))
      end

    {:ok, socket}
  end

  @impl true
  def render(%{show: nil} = assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} current_page="podcasts">
      <div class="synthwave-bg min-h-screen text-white">
        <div class="max-w-3xl mx-auto px-6 py-12">
          <.empty_state palette="leaf" title={gettext("Podcast not found")} />
        </div>
      </div>
    </Layouts.app>
    """
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} current_page="podcasts">
      <div class="synthwave-bg min-h-screen text-white">
        <div class="max-w-3xl mx-auto px-6 py-12">
          <.page_header title={@show.title} subtitle={@show.description} palette="leaf" lamps={false} />

          <.board_panel class="mb-8">
            <b class="block mb-2">{gettext("Subscribe in your podcast app")}</b>
            <div class="flex flex-wrap items-center gap-3">
              <input
                type="text"
                readonly
                value={url(~p"/podcasts/#{@username}/#{@show.slug}/feed.xml")}
                aria-label={gettext("RSS feed")}
                class="px-4 py-2 flex-1 min-w-48"
              />
              <.button
                type="button"
                onclick={"navigator.clipboard.writeText('#{url(~p"/podcasts/#{@username}/#{@show.slug}/feed.xml")}')"}
              >
                {gettext("Copy")}
              </.button>
              <.button href={~p"/podcasts/#{@username}/#{@show.slug}/feed.xml"} variant="ghost">{gettext("RSS feed")}</.button>
            </div>
          </.board_panel>

          <.empty_state :if={@episodes == []} palette="leaf" title={gettext("No episodes yet.")} />

          <.board_title :if={@episodes != []} title={gettext("Episodes")} count={length(@episodes)} />
          <.board_list :if={@episodes != []} palette="leaf">
            <.board_row
              :for={episode <- @episodes}
              id={"episode-#{episode.guid}"}
              title={episode.title}
              subtitle={episode.description}
              navigate={~p"/podcasts/#{@username}/#{@show.slug}/episodes/#{episode.guid}"}
            >
              <div class="relative z-1 pb-4">
                <.audio_player
                  id={"player-#{episode.guid}"}
                  duration={episode.duration_seconds}
                  src={~p"/podcasts/#{@username}/#{@show.slug}/episodes/#{episode.guid}/audio?#{[source: "web"]}"}
                />
              </div>
            </.board_row>
          </.board_list>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
