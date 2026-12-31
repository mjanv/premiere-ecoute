defmodule PremiereEcouteWeb.Twitch.History.HistoryComponents do
  @moduledoc """
  Components shared by the pages of a Twitch history export: the page, its data once they are read, numbers, graphs and rankings.
  """

  use PremiereEcouteWeb, :html

  alias PremiereEcouteWeb.Components.Live.Graph

  @doc """
  Renders a page of the history, under its header.
  """
  @spec history_page(map()) :: Phoenix.LiveView.Rendered.t()
  attr :flash, :map, required: true
  attr :current_scope, :map, default: nil
  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  attr :back, :string, default: nil
  attr :back_label, :string, default: nil
  slot :action, doc: "more buttons of the header"
  slot :inner_block, required: true

  def history_page(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="max-w-7xl mx-auto px-4 md:px-6 py-8">
        <.page_header title={@title} subtitle={@subtitle} palette="plum">
          <:action :if={@back}><.button navigate={@back}>{@back_label || gettext("Overview")}</.button></:action>
          <:action :for={action <- @action}>{render_slot(action)}</:action>
        </.page_header>
        <div class="space-y-6">{render_slot(@inner_block)}</div>
      </div>
    </Layouts.app>
    """
  end

  @doc """
  Renders its content with the data once they are read from the export.
  """
  @spec history_data(map()) :: Phoenix.LiveView.Rendered.t()
  attr :assign, :any, required: true
  slot :inner_block, required: true

  def history_data(assigns) do
    ~H"""
    <.async_result :let={data} assign={@assign}>
      <:loading>
        <.board_panel>
          <p class="board-soft animate-pulse">{gettext("Reading your export…")}</p>
        </.board_panel>
      </:loading>
      <:failed>
        <.empty_state
          title={gettext("This export cannot be read")}
          description={gettext("The file is missing or is not an export from Twitch.")}
        >
          <:action><.button navigate={~p"/twitch/history"} variant="primary">{gettext("Select another file")}</.button></:action>
        </.empty_state>
      </:failed>
      {render_slot(@inner_block, data)}
    </.async_result>
    """
  end

  @doc """
  Renders numbers side by side, with an optional hint under them.
  """
  @spec history_stats(map()) :: Phoenix.LiveView.Rendered.t()
  slot :stat, required: true do
    attr :label, :string, required: true
    attr :hint, :string
  end

  def history_stats(assigns) do
    ~H"""
    <div class="grid grid-cols-2 lg:grid-flow-col lg:auto-cols-fr gap-4">
      <div :for={stat <- @stat} class="board board-panel min-w-0">
        <p class="board-soft">{stat.label}</p>
        <p class="text-2xl md:text-3xl font-extrabold wrap-anywhere">{render_slot(stat)}</p>
        <p :if={stat[:hint]} class="board-soft">{stat[:hint]}</p>
      </div>
    </div>
    """
  end

  @doc """
  Renders a panel with its title, and its choices at the end of the line.
  """
  @spec history_panel(map()) :: Phoenix.LiveView.Rendered.t()
  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  slot :tool
  slot :inner_block, required: true

  def history_panel(assigns) do
    ~H"""
    <.board_panel>
      <div class="flex flex-wrap items-center justify-between gap-x-6 gap-y-3 mb-5">
        <div>
          <h2 class="board-title mb-0">{@title}</h2>
          <p :if={@subtitle} class="board-soft">{@subtitle}</p>
        </div>
        <div :if={@tool != []} class="flex flex-wrap items-center gap-3">{render_slot(@tool)}</div>
      </div>
      {render_slot(@inner_block)}
    </.board_panel>
    """
  end

  @doc """
  Renders a graph. The other attributes are the ones of `PremiereEcouteWeb.Components.Live.Graph`.
  """
  @spec history_graph(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :data, :list, required: true
  attr :x, :string, default: "date"
  attr :y, :string, required: true
  attr :options, :map, default: %{}, doc: "`stack_by`, `sort` and `format_type`"

  def history_graph(assigns) do
    ~H"""
    <.live_component module={Graph} id={@id} title="" data={@data} x={@x} y={@y} {@options} />
    """
  end

  @doc """
  Renders the choice of a period, which sends `event` with the `period`, and the `graph` it is for when there is one.
  """
  @spec period_choices(map()) :: Phoenix.LiveView.Rendered.t()
  attr :selected, :string, required: true
  attr :periods, :list, default: ~w(week month year)
  attr :event, :string, default: "select_period"
  attr :graph, :string, default: nil

  def period_choices(assigns) do
    ~H"""
    <.board_choices label={gettext("Period")}>
      <:choice
        :for={period <- @periods}
        selected={@selected == period}
        event={@event}
        value={if @graph, do: %{graph: @graph, period: period}, else: %{period: period}}
      >
        {period_label(period)}
      </:choice>
    </.board_choices>
    """
  end

  @doc """
  Renders the choice of how many lines are shown, which sends `update_top_n`.
  """
  @spec top_choice(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :value, :integer, required: true
  attr :max, :integer, required: true

  def top_choice(assigns) do
    ~H"""
    <form id={@id} phx-change="update_top_n">
      <label class="flex items-center gap-3">
        <span class="font-bold whitespace-nowrap">{gettext("Top %{count}", count: min(@value, @max))}</span>
        <input type="range" min="1" max={max(@max, 1)} value={@value} name="value" class="w-40 md:w-64 cursor-pointer accent-primary" />
      </label>
    </form>
    """
  end

  @doc """
  Renders the choice of several names in a list that drops, each of which sends `event` with its name under `key`.
  """
  @spec names_choice(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :names, :list, required: true
  attr :selected, :list, required: true
  attr :open, :boolean, required: true
  attr :event, :string, required: true
  attr :key, :string, required: true

  def names_choice(assigns) do
    ~H"""
    <div class="relative" phx-click-away={@open && "toggle_dropdown"}>
      <.button type="button" variant="outline" phx-click="toggle_dropdown" aria-expanded={to_string(@open)} aria-controls={@id}>
        {if @selected == [], do: @label, else: gettext("%{count} selected", count: length(@selected))}
        <.icon name="hero-chevron-down" class="w-4 h-4" />
      </.button>
      <div :if={@open} id={@id} class="board-drop board-drop-menu max-sm:left-0 max-sm:right-auto">
        <label :for={name <- @names} class="board-drop-item">
          <input type="checkbox" class="checkbox" phx-click={@event} checked={name in @selected} {%{"phx-value-#{@key}" => name}} />
          <span class="min-w-0 truncate">{name}</span>
        </label>
      </div>
    </div>
    """
  end

  @doc """
  Renders names from the first to the last, with what they are ranked by.
  """
  @spec ranking(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :rows, :list, required: true, doc: "pairs of a name and what it is ranked by"

  def ranking(assigns) do
    ~H"""
    <ol id={@id} class="board-lines max-h-[36rem] overflow-y-auto">
      <li :for={{{name, value}, index} <- Enum.with_index(@rows, 1)} class="flex items-baseline gap-4 py-3 pr-3">
        <span class="w-10 shrink-0 board-soft tabular-nums">{index}</span>
        <b class="min-w-0 flex-1 wrap-anywhere">{name}</b>
        <span class="shrink-0">{value}</span>
      </li>
    </ol>
    """
  end

  defp period_label("day"), do: gettext("Day")
  defp period_label("week"), do: gettext("Week")
  defp period_label("month"), do: gettext("Month")
  defp period_label("year"), do: gettext("Year")
end
