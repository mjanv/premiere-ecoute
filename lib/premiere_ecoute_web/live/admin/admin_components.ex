defmodule PremiereEcouteWeb.Admin.AdminComponents do
  @moduledoc """
  Shared function components for admin LiveViews.

  Provides consistent page headers, stat cards, and search bars
  reused across all admin management pages.
  """

  use Phoenix.Component
  use Gettext, backend: PremiereEcoute.Gettext

  alias PremiereEcouteWeb.Components.PageHeader
  alias PremiereEcouteWeb.CoreComponents

  # ---------------------------------------------------------------------------
  # Page header
  # ---------------------------------------------------------------------------

  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  attr :back, :string, default: "/admin"
  attr :back_label, :string, default: nil, doc: "the dashboard by default"
  attr :lamps, :boolean, default: true

  slot :action, doc: "the other buttons of the header"

  @spec admin_page_header(map()) :: Phoenix.LiveView.Rendered.t()
  def admin_page_header(assigns) do
    ~H"""
    <PageHeader.page_header title={@title} subtitle={@subtitle} palette="moss" lamps={@lamps}>
      <:action>
        <CoreComponents.button navigate={@back}>{@back_label || gettext("Dashboard")}</CoreComponents.button>
      </:action>
      <:action :for={action <- @action}>{render_slot(action)}</:action>
    </PageHeader.page_header>
    """
  end

  # ---------------------------------------------------------------------------
  # Stat card
  # ---------------------------------------------------------------------------

  attr :value, :any, required: true
  attr :label, :string, required: true
  attr :navigate, :string, default: nil

  @spec stat_card(map()) :: Phoenix.LiveView.Rendered.t()
  def stat_card(%{navigate: nil} = assigns) do
    ~H"""
    <div class="board board-panel">
      <.stat value={@value} label={@label} />
    </div>
    """
  end

  def stat_card(assigns) do
    ~H"""
    <.link navigate={@navigate} class="board board-panel board-hover block">
      <.stat value={@value} label={@label} />
    </.link>
    """
  end

  defp stat(assigns) do
    ~H"""
    <p class="text-3xl font-extrabold">{@value}</p>
    <p class="board-soft">{@label}</p>
    """
  end

  # ---------------------------------------------------------------------------
  # Search bar
  # ---------------------------------------------------------------------------

  attr :id, :string, default: "search-form"
  attr :value, :string, default: ""
  attr :placeholder, :string, default: "Search…"
  attr :event, :string, default: "search"
  attr :name, :string, default: "search"
  slot :extra

  @spec search_bar(map()) :: Phoenix.LiveView.Rendered.t()
  def search_bar(assigns) do
    ~H"""
    <form id={@id} phx-change={@event} class="flex gap-3 mb-4">
      <div class="relative flex-1">
        <svg
          class="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-gray-400"
          fill="none"
          stroke="currentColor"
          viewBox="0 0 24 24"
        >
          <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0" />
        </svg>
        <input
          type="text"
          name={@name}
          value={@value}
          placeholder={@placeholder}
          class="w-full pl-9 pr-4 py-2 text-sm"
          phx-debounce="300"
        />
      </div>
      {render_slot(@extra)}
    </form>
    """
  end

  @doc "Palette of the tag of a role."
  @spec role_palette(atom()) :: String.t()
  def role_palette(:admin), do: "rose"
  def role_palette(:streamer), do: "lilac"
  def role_palette(:viewer), do: "sky"
  def role_palette(:bot), do: "coral"
end
