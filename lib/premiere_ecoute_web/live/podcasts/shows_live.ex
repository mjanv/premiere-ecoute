defmodule PremiereEcouteWeb.Podcasts.ShowsLive do
  @moduledoc """
  Public index of a streamer's published podcast shows.
  """

  use PremiereEcouteWeb, :live_view

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Podcasts

  @impl true
  def mount(%{"username" => username}, _session, socket) do
    shows =
      case Accounts.get_user_by_username(username) do
        nil -> []
        user -> user |> Podcasts.shows_for_user() |> Enum.filter(& &1.published)
      end

    {:ok, assign(socket, username: username, shows: shows)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} current_page="podcasts">
      <div class="synthwave-bg min-h-screen text-white">
        <div class="max-w-6xl mx-auto px-6 py-12">
          <.page_header
            title={gettext("Podcasts")}
            subtitle={gettext("Podcasts by %{username}", username: @username)}
            palette="leaf"
          />

          <.empty_state :if={@shows == []} palette="leaf" title={gettext("No podcasts published yet.")} />

          <.board_list :if={@shows != []} palette="leaf">
            <.board_row
              :for={show <- @shows}
              id={"show-#{show.id}"}
              title={show.title}
              subtitle={show.description}
              cover={show.cover_key && ~p"/podcasts/shows/#{show.id}/cover"}
              icon="podcasts"
              navigate={~p"/podcasts/#{@username}/#{show.slug}"}
            />
          </.board_list>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
