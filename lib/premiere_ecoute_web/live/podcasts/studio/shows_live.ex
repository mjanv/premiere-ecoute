defmodule PremiereEcouteWeb.Podcasts.Studio.ShowsLive do
  @moduledoc """
  Streamer studio: list of the current streamer's own podcast shows (published + drafts).
  """

  use PremiereEcouteWeb, :live_view

  alias PremiereEcoute.Podcasts

  @impl true
  def mount(_params, _session, %{assigns: %{current_scope: scope}} = socket) do
    {:ok, assign(socket, shows: Podcasts.shows_for_user(scope.user))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} current_page="podcasts">
      <div class="synthwave-bg min-h-screen text-white">
        <div class="max-w-6xl mx-auto px-6 py-12">
          <.page_header title={gettext("My podcasts")} palette="leaf">
            <:action>
              <.button navigate={~p"/studio/podcasts/new"} variant="pixel">
                <.icon name="hero-plus" class="w-4 h-4" /> {gettext("New show")}
              </.button>
            </:action>
          </.page_header>

          <.empty_state :if={@shows == []} palette="leaf" title={gettext("You have no podcast shows yet.")}>
            <:action>
              <.button navigate={~p"/studio/podcasts/new"} variant="primary">{gettext("New show")}</.button>
            </:action>
          </.empty_state>

          <.board_list :if={@shows != []} palette="leaf">
            <.board_row
              :for={show <- @shows}
              id={"show-#{show.id}"}
              title={show.title}
              subtitle={show.description}
              cover={show.cover_key && ~p"/podcasts/shows/#{show.id}/cover"}
              icon="podcasts"
              navigate={~p"/studio/podcasts/#{show.id}"}
            >
              <:fact>
                <.status_badge :if={show.published} variant="success">{gettext("Published")}</.status_badge>
                <.status_badge :if={!show.published}>{gettext("Draft")}</.status_badge>
              </:fact>
            </.board_row>
          </.board_list>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
