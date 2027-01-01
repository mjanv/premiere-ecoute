defmodule PremiereEcouteWeb.Components.Board do
  @moduledoc """
  The content of a page, under its header: dark boards with dotted lines.

  A list is a `board_title/1` over a `board_list/1` of `board_row/1`. A form is a `board_panel/1` with fields and `board_setting/1`. A strip
  of filters is a `board_bar/1`. What something is, is a `board_tag/1`, its state a `status_badge/1`, an empty page an `empty_state/1`.
  """

  use Phoenix.Component
  use Gettext, backend: PremiereEcoute.Gettext

  import PremiereEcouteWeb.Components.Images, only: [cover: 1]
  import PremiereEcouteWeb.Components.PixelIcon, only: [pixel_icon: 1]

  @lamps 20

  @doc """
  Renders the title of a part of a page, with the number of things in it.
  """
  @spec board_title(map()) :: Phoenix.LiveView.Rendered.t()
  attr :title, :string, required: true
  attr :count, :integer, default: nil
  attr :class, :any, default: nil
  attr :rest, :global
  slot :action, doc: "links or buttons, at the end of the line"

  def board_title(assigns) do
    ~H"""
    <h2 class={["board-title", @class]} {@rest}>
      {@title} <span :if={@count} class="board-title-count">{@count}</span>
      <span :if={@action != []} class="board-title-actions">{render_slot(@action)}</span>
    </h2>
    """
  end

  @doc """
  Renders a list of `board_row/1`. The palette is the one of the header of the page.
  """
  @spec board_list(map()) :: Phoenix.LiveView.Rendered.t()
  attr :palette, :string, default: "plum", doc: "palette of the pixel cards"
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def board_list(assigns) do
    ~H"""
    <div class={["board board-rows", "pixel-#{@palette}", @class]} {@rest}>{render_slot(@inner_block)}</div>
    """
  end

  @doc """
  Renders a row: a cover, a title and a subtitle, what is known of it and its buttons.

  With a link, the whole row opens it, except its buttons and what leads it.

  ## Examples

      <.board_row id={"collection-\#{c.id}"} title={c.title} cover={c.cover_url} navigate={~p"/collections/\#{c.id}"}>
        <:fact><.board_lamps count={34} total={60} /></:fact>
        <:tool><.button size="sm">{gettext("Resume")}</.button></:tool>
      </.board_row>
  """
  @spec board_row(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  attr :cover, :any, default: false, doc: "URL of the cover. The icon is drawn when it is nil, nothing when it is false"
  attr :icon, :string, default: "sessions", doc: "name of the `pixel_icon/1` drawn without a cover, a record by default"
  attr :navigate, :string, default: nil
  attr :patch, :string, default: nil
  attr :href, :string, default: nil
  attr :class, :any, default: nil
  attr :rest, :global
  slot :lead, doc: "a box to tick, before the cover"
  slot :fact, doc: "states, lamps, dates"
  slot :tool, doc: "buttons"
  slot :inner_block, doc: "more lines, under the row"

  def board_row(assigns) do
    ~H"""
    <div id={@id} class={["board-row", @class]} {@rest}>
      <div class="board-row-main">
        <div :if={@lead != []} class="board-lead">{render_slot(@lead)}</div>
        <div :if={@cover != false} class="board-cover">
          <.pixel_icon name={@icon} class="w-9 h-9" />
          <.cover :if={@cover} src={@cover} />
        </div>
        <div class="board-text">
          <.link :if={@navigate || @patch || @href} navigate={@navigate} patch={@patch} href={@href} class="board-link">
            <b>{@title}</b>
          </.link>
          <b :if={!(@navigate || @patch || @href)}>{@title}</b>
          <span :if={@subtitle not in [nil, ""]} class="board-soft">{@subtitle}</span>
        </div>
        <div :if={@fact != []} class="board-facts">{render_slot(@fact)}</div>
        <div :if={@tool != []} class="board-tools">{render_slot(@tool)}</div>
      </div>
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  Renders what something is, such as "Album" or "Streamer", in a box. What it is at is a `status_badge/1`.
  """
  @spec board_tag(map()) :: Phoenix.LiveView.Rendered.t()
  attr :palette, :string, default: nil, doc: "palette of the pixel cards, the one of the list when there is none"
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def board_tag(assigns) do
    ~H"""
    <span class={["board-tag", @palette && "pixel-#{@palette}", @class]} {@rest}>{render_slot(@inner_block)}</span>
    """
  end

  @doc """
  Renders how far something is, in lamps: one for each thing, up to twenty. Over that, twenty lamps share them: one is lit as soon as it has
  begun, the last one only when it is over.
  """
  @spec board_lamps(map()) :: Phoenix.LiveView.Rendered.t()
  attr :count, :integer, required: true
  attr :total, :integer, required: true
  attr :label, :string, default: nil, doc: "what they count, shown on hover. `count / total` by default"

  def board_lamps(assigns) do
    assigns =
      assign(assigns,
        lamps: assigns.total |> min(@lamps) |> max(1),
        lit: lit(assigns.count, assigns.total),
        label: assigns.label || "#{assigns.count} / #{assigns.total}"
      )

    ~H"""
    <span class="board-lamps" role="img" aria-label={@label} title={@label}>
      <i :for={lamp <- 1..@lamps} class={lamp <= @lit && "lit"}></i>
    </span>
    """
  end

  defp lit(count, total) when count <= 0 or total <= 0, do: 0
  defp lit(count, total) when total <= @lamps, do: min(count, total)
  defp lit(count, total) when count >= total, do: @lamps
  defp lit(count, total), do: count |> Kernel.*(@lamps) |> div(total) |> max(1)

  @doc """
  Renders a panel, with an optional title and its buttons at the bottom.
  """
  @spec board_panel(map()) :: Phoenix.LiveView.Rendered.t()
  attr :title, :string, default: nil
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block, required: true
  slot :button

  def board_panel(assigns) do
    ~H"""
    <section class={["board board-panel", @class]} {@rest}>
      <h2 :if={@title} class="board-title">{@title}</h2>
      {render_slot(@inner_block)}
      <div :if={@button != []} class="board-buttons">{render_slot(@button)}</div>
    </section>
    """
  end

  @doc """
  Renders a step of a form that goes step by step: its number, its title and its content.

  The steps are in a container with the hook `AriadneThread`, which links their numbers.
  """
  @spec board_step(map()) :: Phoenix.LiveView.Rendered.t()
  attr :number, :integer, required: true
  attr :title, :string, required: true
  slot :inner_block, required: true

  def board_step(assigns) do
    ~H"""
    <div class="mb-8 relative" id={"step-#{@number}"}>
      <div class="flex items-center gap-4 mb-4">
        <div id={"step-circle-#{@number}"} class="board-step">{@number}</div>
        <h2 class="board-title mb-0">{@title}</h2>
      </div>
      <div class="sm:ml-16">{render_slot(@inner_block)}</div>
    </div>
    """
  end

  @doc """
  Renders a setting: its name, what it does, and its control in the inner block.
  """
  @spec board_setting(map()) :: Phoenix.LiveView.Rendered.t()
  attr :title, :string, required: true
  attr :description, :string, default: nil
  slot :inner_block, required: true

  def board_setting(assigns) do
    ~H"""
    <div class="board-setting">
      <div class="min-w-0">
        <b class="block">{@title}</b>
        <span :if={@description} class="board-soft">{@description}</span>
      </div>
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  Renders a switch. The event is in its `phx-click`, or in the form it belongs to when it has a name.
  """
  @spec board_switch(map()) :: Phoenix.LiveView.Rendered.t()
  attr :checked, :boolean, required: true
  attr :label, :string, required: true, doc: "for the screen readers"
  attr :name, :string, default: nil
  attr :value, :string, default: "on"
  attr :rest, :global, include: ~w(disabled)

  def board_switch(%{name: name} = assigns) when is_binary(name) do
    ~H"""
    <label class="board-switch">
      <input type="checkbox" name={@name} value={@value} checked={@checked} aria-label={@label} class="sr-only" {@rest} />
    </label>
    """
  end

  def board_switch(assigns) do
    ~H"""
    <button type="button" role="switch" aria-checked={to_string(@checked)} aria-label={@label} class="board-switch" {@rest}></button>
    """
  end

  @doc """
  Renders a strip for a search and choices.
  """
  @spec board_bar(map()) :: Phoenix.LiveView.Rendered.t()
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def board_bar(assigns) do
    ~H"""
    <div class={["board-bar", @class]} {@rest}>{render_slot(@inner_block)}</div>
    """
  end

  @doc """
  Renders the period that is shown between two arrows, which send `navigate` with a `direction`. Without them, only the period.
  """
  @spec board_pager(map()) :: Phoenix.LiveView.Rendered.t()
  attr :label, :string, required: true
  attr :arrows, :boolean, default: true

  def board_pager(assigns) do
    ~H"""
    <div class="board-pager">
      <button :if={@arrows} type="button" phx-click="navigate" phx-value-direction="previous" aria-label={gettext("Previous period")}>
        <span class="hero-chevron-left w-5 h-5"></span>
      </button>
      <span>{@label}</span>
      <button :if={@arrows} type="button" phx-click="navigate" phx-value-direction="next" aria-label={gettext("Next period")}>
        <span class="hero-chevron-right w-5 h-5"></span>
      </button>
    </div>
    """
  end

  @doc """
  Renders choices, one of which is selected.

  ## Examples

      <.board_choices label={gettext("Period")}>
        <:choice :for={p <- [:month, :year]} selected={p == @period} event="period" value={%{period: p}}>{p}</:choice>
      </.board_choices>
  """
  @spec board_choices(map()) :: Phoenix.LiveView.Rendered.t()
  attr :label, :string, required: true, doc: "for the screen readers"
  attr :class, :any, default: nil

  slot :choice, required: true do
    attr :selected, :boolean, required: true
    attr :event, :string, required: true
    attr :value, :map, doc: "the `phx-value-*` of the event"
  end

  def board_choices(assigns) do
    ~H"""
    <div class={["board-choices", @class]} role="group" aria-label={@label}>
      <button
        :for={choice <- @choice}
        type="button"
        class="board-choice"
        aria-pressed={to_string(choice.selected)}
        phx-click={!choice.selected && choice.event}
        {Map.new(choice[:value] || %{}, fn {key, value} -> {"phx-value-#{key}", value} end)}
      >
        {render_slot(choice)}
      </button>
    </div>
    """
  end
end
