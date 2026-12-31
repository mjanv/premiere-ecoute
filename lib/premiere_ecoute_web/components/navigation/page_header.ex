defmodule PremiereEcouteWeb.Components.PageHeader do
  @moduledoc """
  Renders a consistent page header with title, subtitle, and optional action buttons.
  """

  use Phoenix.Component

  import PremiereEcouteWeb.Components.PixelCard, only: [pixel_title: 1]

  @doc """
  Renders a page header with title, subtitle and optional action buttons.

  The title is in lamps, which only know the letters without accents: set `lamps` to false for a name typed by a user.

  ## Examples

      <.page_header
        title="My Sessions"
        subtitle="Manage your listening sessions and track your music discoveries"
      />

      <.page_header
        title="My Billboards"
        subtitle="Manage your music billboard campaigns and collect playlist submissions"
      >
        <:action>
          <.button navigate={~p"/billboards/new"} variant="pixel">New Billboard</.button>
        </:action>
      </.page_header>
  """
  @spec page_header(map()) :: Phoenix.LiveView.Rendered.t()
  attr :title, :string, required: true, doc: "The main page title"
  attr :subtitle, :string, default: nil, doc: "Optional subtitle description"
  attr :class, :string, default: "mb-8", doc: "Additional CSS classes"

  attr :lamps, :boolean, default: true, doc: "whether the title is in lamps"
  attr :palette, :string, default: "plum", doc: "palette of the pixel cards"

  attr :actions, :string,
    default: "strip",
    values: ~w(strip side),
    doc: "where the buttons are: next to the subtitle, or as tall keys at the side, for one or two short labels"

  slot :action, doc: "the buttons: `variant=\"pixel\"` for the main one. With `aria-pressed`, they are switches"

  def page_header(assigns) do
    ~H"""
    <header class={["page-header", @actions == "side" && "page-header-side", "pixel-#{@palette}", @class]}>
      <h1 :if={@lamps} class="page-header-lamps"><.pixel_title id="page-title" title={@title} cell={8} board="plate" /></h1>
      <h1 :if={!@lamps} class="page-header-title">{@title}</h1>
      <p :if={@subtitle}>{@subtitle}</p>
      <div :if={@action != []} class="page-header-actions">
        {render_slot(@action)}
      </div>
    </header>
    """
  end
end
