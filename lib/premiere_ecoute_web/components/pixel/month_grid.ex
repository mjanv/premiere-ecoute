defmodule PremiereEcouteWeb.Components.MonthGrid do
  @moduledoc """
  A month in square days, as the one of the streamer Wrapped: what is on a day fills it, and the days with nothing are in dots.
  """

  use Phoenix.Component
  use Gettext, backend: PremiereEcoute.Gettext

  alias PremiereEcouteWeb.Dates

  @doc """
  Renders a month. Alone, an item takes its whole day; two are on its diagonal, more are in a grid.

  Without `day_path`, or when it returns `nil`, a day is not a link.

  ## Examples

      <.month_grid id="planning" month={~D[2027-05-01]} today={@today} items={%{~D[2027-05-14] => [album]}}>
        <:item :let={album}><.pixel_picture id={"album-\#{album.id}"} src={album.cover_url} colors dot={2} /></:item>
      </.month_grid>
  """
  @spec month_grid(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :month, :any, required: true, doc: "its first day"
  attr :today, :any, required: true
  attr :items, :map, required: true, doc: "lists of items by date"
  attr :day_path, :any, default: nil, doc: "function that returns the address a day opens, or nil"
  attr :class, :any, default: nil
  attr :rest, :global

  slot :item, required: true, doc: "what fills its part of the day, given an item"

  def month_grid(assigns) do
    assigns =
      assign(assigns,
        days: Date.range(assigns.month, Date.end_of_month(assigns.month)),
        offset: Date.day_of_week(assigns.month),
        # 4 January 2027 is a Monday
        weekdays: for(day <- 4..10, do: Dates.strftime(Date.new!(2027, 1, day), "%A"))
      )

    ~H"""
    <div id={@id} class={["month-grid", @class]} {@rest}>
      <span :for={weekday <- @weekdays} class="month-weekday" title={weekday}>{weekday |> String.first() |> String.upcase()}</span>
      <div
        :for={day <- @days}
        data-day={day}
        class={[
          "month-day",
          day == @today && "month-day-today",
          Date.compare(day, @today) == :lt && "month-day-past",
          Map.get(@items, day, []) == [] && "month-day-empty"
        ]}
        style={[if(day.day == 1, do: "grid-column-start: #{@offset};", else: ""), "--columns: #{columns(Map.get(@items, day, []))}"]}
      >
        <.link
          :if={@day_path && @day_path.(day)}
          patch={@day_path.(day)}
          class="month-day-link"
          aria-label={gettext("Add an album on %{date}", date: Dates.strftime(day, "%B %d, %Y"))}
        >
          <span class="hero-plus"></span>
        </.link>
        <span class="month-number">{day.day}</span>
        <div :if={Map.get(@items, day, []) != []} class={["month-items", length(@items[day]) == 2 && "month-items-pair"]}>
          <%= for item <- @items[day] do %>
            {render_slot(@item, item)}
          <% end %>
        </div>
      </div>
    </div>
    """
  end

  defp columns(items), do: items |> length() |> max(1) |> :math.sqrt() |> ceil()
end
