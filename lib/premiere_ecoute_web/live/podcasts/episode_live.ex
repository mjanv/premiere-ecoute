defmodule PremiereEcouteWeb.Podcasts.EpisodeLive do
  @moduledoc """
  Public, shareable page for a single published episode: metadata, an in-page player, and a link
  back to the show.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Podcasts.Components

  alias PremiereEcoute.Podcasts
  alias PremiereEcoute.Podcasts.Show

  @impl true
  def mount(%{"username" => username, "show_slug" => slug, "guid" => guid}, _session, socket) do
    socket =
      with %Show{id: show_id} = show <- Podcasts.get_published_show(username, slug),
           %{} = episode <- Podcasts.get_published_episode(show_id, guid) do
        assign(socket, username: username, show: show, episode: episode)
      else
        _ -> assign(socket, username: username, show: nil, episode: nil)
      end

    {:ok, socket}
  end

  @impl true
  def render(%{episode: nil} = assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} current_page="podcasts">
      <div class="synthwave-bg min-h-screen text-white">
        <div class="max-w-3xl mx-auto px-6 py-12">
          <.empty_state palette="leaf" title={gettext("Episode not found")} />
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
          <.page_header title={@episode.title} subtitle={number(@episode)} palette="leaf" lamps={false}>
            <:action>
              <.button navigate={~p"/podcasts/#{@username}/#{@show.slug}"}>{@show.title}</.button>
            </:action>
          </.page_header>

          <.board_panel>
            <p class="mb-5 whitespace-pre-line">{@episode.description}</p>
            <.audio_player
              id={"player-#{@episode.guid}"}
              duration={@episode.duration_seconds}
              src={~p"/podcasts/#{@username}/#{@show.slug}/episodes/#{@episode.guid}/audio?#{[source: "web"]}"}
            />
            <div class="mt-5">
              <.button
                type="button"
                onclick={"navigator.clipboard.writeText('#{url(~p"/podcasts/#{@username}/#{@show.slug}/episodes/#{@episode.guid}")}')"}
              >
                {gettext("Copy link")}
              </.button>
            </div>
          </.board_panel>
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp number(episode) do
    [{"S", episode.season}, {"E", episode.episode_number}]
    |> Enum.filter(fn {_letter, number} -> number end)
    |> Enum.map_join(" ", fn {letter, number} -> "#{letter}#{number}" end)
  end
end
