defmodule PremiereEcouteWeb.Awards.Components do
  @moduledoc """
  Shared components of the album of the year pages.
  """

  use PremiereEcouteWeb, :html

  @doc "Compact album row of a nominee: cover, name and artist."
  attr :nominee, :map, required: true
  attr :class, :string, default: nil
  slot :inner_block

  @spec nominee_row(map()) :: Phoenix.LiveView.Rendered.t()
  def nominee_row(assigns) do
    ~H"""
    <div class={["flex items-center gap-3 min-w-0", @class]}>
      <div class="w-12 h-12 rounded-md overflow-hidden flex-shrink-0 bg-base-300">
        <.cover src={@nominee.cover_url} alt={@nominee.name} class="w-full h-full object-cover" />
      </div>
      <div class="min-w-0 flex-1">
        <p class="text-sm font-semibold text-surface truncate">{@nominee.name}</p>
        <p class="text-xs text-surface-muted truncate">{@nominee.artist}</p>
      </div>
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc "Ranked results of an award."
  attr :results, :map, required: true

  @spec results(map()) :: Phoenix.LiveView.Rendered.t()
  def results(assigns) do
    ~H"""
    <.card>
      <div class="flex items-center justify-between mb-4">
        <h2 class="text-lg font-semibold text-surface">{gettext("Results")}</h2>
        <span class="text-sm text-surface-muted">
          {ngettext("1 ballot", "%{count} ballots", @results.ballots)}
        </span>
      </div>
      <%= if @results.rows == [] do %>
        <.empty_state
          icon="hero-trophy"
          title={gettext("No ballots yet")}
          description={gettext("Results show up as soon as viewers vote.")}
          size="sm"
        />
      <% else %>
        <ol class="space-y-3">
          <li :for={row <- @results.rows} class="flex items-center gap-4">
            <span class="w-8 text-right text-lg font-bold text-surface-muted">{row.rank}</span>
            <.nominee_row nominee={row.nominee}>
              <div class="text-right flex-shrink-0">
                <p class="text-sm font-semibold text-surface">{ngettext("1 pt", "%{count} pts", row.points)}</p>
                <p class="text-xs text-surface-muted">
                  {ngettext("1 first place", "%{count} first places", row.first_places)}
                </p>
              </div>
            </.nominee_row>
          </li>
        </ol>
      <% end %>
    </.card>
    """
  end
end
