defmodule PremiereEcouteWeb.Components.Navigation.DayNav do
  @moduledoc """
  Day navigation component for the radio viewer.

  Renders prev/next day arrows with visibility controlled by date bounds.
  """

  use Phoenix.Component

  import PremiereEcouteWeb.Components.PixelCard, only: [pixel_title: 1]

  alias PremiereEcouteWeb.Dates
  use PremiereEcouteWeb, :verified_routes

  @doc """
  Renders a previous/next day navigation header.

  Arrows are only rendered when navigation is possible within the retention window.
  """
  attr :username, :string, required: true
  attr :date, Date, required: true
  attr :today, Date, required: true
  attr :oldest_date, Date, required: true

  @spec day_nav(map()) :: Phoenix.LiveView.Rendered.t()
  def day_nav(assigns) do
    ~H"""
    <header class="page-header page-header-days pixel-mint mb-8">
      <div class="page-header-actions">
        <%= if Date.compare(@date, @oldest_date) == :gt do %>
          <.link
            patch={~p"/radio/#{@username}/#{Date.to_iso8601(Date.add(@date, -1))}"}
            class="btn"
            aria-label="Previous day"
          >
            <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M15 19l-7-7 7-7" />
            </svg>
          </.link>
        <% end %>
      </div>

      <h1 class="page-header-lamps">
        <.pixel_title id="day-title" title={Dates.strftime(@date, "%-d %B %Y")} cell={8} board="plate" />
      </h1>

      <div class="page-header-actions">
        <%= if Date.compare(@date, @today) == :lt do %>
          <.link
            patch={
              if Date.add(@date, 1) == @today,
                do: ~p"/radio/#{@username}/today",
                else: ~p"/radio/#{@username}/#{Date.to_iso8601(Date.add(@date, 1))}"
            }
            class="btn"
            aria-label="Next day"
          >
            <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 5l7 7-7 7" />
            </svg>
          </.link>
        <% end %>
      </div>
    </header>
    """
  end
end
