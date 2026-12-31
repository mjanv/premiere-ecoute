defmodule PremiereEcouteWeb.Components.EmptyState do
  @moduledoc """
  Empty state components for consistent empty data presentations.
  """

  use Phoenix.Component

  import PremiereEcouteWeb.Components.PixelCard, only: [pixel_picture: 1]

  alias PremiereEcouteWeb.CoreComponents

  @doc """
  Renders an empty state with waves, a title, description, and optional action.

  ## Examples
  use Phoenix.Component
      <.empty_state
        title="No Albums Yet"
        description="You haven't added any albums to your library."
      />

      <.empty_state
        title="No Sessions"
        description="No listening sessions have been created yet."
      >
        <:action>
          <.link navigate="/sessions/new" class="btn btn-primary">
            Create Session
          </.link>
        </:action>
      </.empty_state>
  """
  @spec empty_state(map()) :: Phoenix.LiveView.Rendered.t()
  attr :title, :string, required: true, doc: "Main title for the empty state"
  attr :description, :string, default: nil, doc: "Description text explaining the empty state"
  attr :size, :string, default: "md", values: ~w(sm md lg), doc: "Size of the waves"
  attr :palette, :string, default: "plum", doc: "palette of the pixel cards"
  attr :class, :string, default: nil
  attr :rest, :global

  slot :action, doc: "Optional action button or link"

  def empty_state(assigns) do
    ~H"""
    <div class={["board board-empty", "pixel-#{@palette}", @class]} style={"--waves: #{waves(@size)}"} {@rest}>
      <div class="board-waves"><.pixel_picture id={"empty-#{:erlang.phash2(@title)}"} dot={4} /></div>
      <b>{@title}</b>
      <span :if={@description} class="board-soft">{@description}</span>
      <div :if={@action != []} class="board-empty-action">{render_slot(@action)}</div>
    </div>
    """
  end

  defp waves("sm"), do: "6rem"
  defp waves("md"), do: "11rem"
  defp waves("lg"), do: "14rem"

  @doc """
  Renders a simple empty state for lists/tables.

  ## Examples

      <.empty_list
        message="No items found"
        icon="hero-inbox"
      />

      <.empty_list message="No results match your search">
        <:action>
          <button phx-click="clear_search" class="text-purple-400 hover:text-purple-300">
            Clear search
          </button>
        </:action>
      </.empty_list>
  """
  @spec empty_list(map()) :: Phoenix.LiveView.Rendered.t()
  attr :message, :string, required: true, doc: "Empty list message"
  attr :icon, :string, default: "hero-inbox", doc: "Heroicon name"
  attr :class, :string, default: nil
  attr :rest, :global

  slot :action, doc: "Optional action"

  def empty_list(assigns) do
    ~H"""
    <div
      class={[
        "text-center py-12",
        @class
      ]}
      {@rest}
    >
      <CoreComponents.icon name={@icon} class="w-12 h-12 text-surface-muted mx-auto mb-4" />
      <p class="text-surface-muted text-lg">{@message}</p>
      <%= if @action != [] do %>
        <div class="mt-4">
          {render_slot(@action)}
        </div>
      <% end %>
    </div>
    """
  end
end
