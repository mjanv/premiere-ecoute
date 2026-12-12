defmodule PremiereEcouteWeb.Agenda.AgendaLive do
  @moduledoc """
  Public agenda of ticket sales as a month calendar: each phase opening sits on its day, in the viewer's zone.
  Beside it, a logged-in visitor's bookmarked openings of the month, then phases with no date yet. The month
  lives in the url.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Agenda.Components

  alias PremiereEcoute.Agenda
  alias PremiereEcouteCore.FeatureFlag

  @fallback_zone "Europe/Paris"

  @impl true
  def mount(_params, _session, socket) do
    user = if socket.assigns[:current_scope], do: socket.assigns.current_scope.user

    if FeatureFlag.disabled?(:agenda, for: user) do
      {:ok, push_navigate(socket, to: ~p"/home")}
    else
      {:ok,
       socket
       |> assign(:user, user)
       |> assign(:timezone, browser_timezone(socket))
       |> assign(:bookmarked, Agenda.bookmarked_sale_ids(user))}
    end
  end

  @impl true
  def handle_params(params, _url, socket) do
    zone = socket.assigns.timezone || @fallback_zone
    today = DateTime.now!(zone, Tzdata.TimeZoneDatabase) |> DateTime.to_date()
    month = parse_month(params["month"]) || Date.beginning_of_month(today)

    grid_start = Date.beginning_of_week(month, :monday)
    grid_end = month |> Date.end_of_month() |> Date.end_of_week(:monday)
    days = Date.range(grid_start, grid_end) |> Enum.to_list()

    openings =
      midnight(grid_start, zone)
      |> Agenda.openings(midnight(Date.add(grid_end, 1), zone))
      |> Enum.group_by(&(&1.at |> DateTime.shift_zone!(zone, Tzdata.TimeZoneDatabase) |> DateTime.to_date()))

    {:noreply,
     socket
     |> assign(:zone, zone)
     |> assign(:today, today)
     |> assign(:month, month)
     |> assign(:weeks, Enum.chunk_every(days, 7))
     |> assign(:openings, openings)
     |> assign(:announced, Agenda.announced())}
  end

  defp agenda_path(month), do: ~p"/agenda?#{[month: Calendar.strftime(month, "%Y-%m")]}"

  # Days of the month that have openings, in order, with their openings, optionally narrowed to some sales.
  defp month_days(weeks, month, openings, keep \\ fn _ -> true end) do
    for day <- List.flatten(weeks),
        day.month == month.month,
        entries = openings |> Map.get(day, []) |> Enum.filter(&keep.(&1.sale)),
        entries != [] do
      {day, entries}
    end
  end

  attr :days, :list, required: true
  attr :today, Date, required: true
  attr :zone, :string, required: true
  attr :bookmarked, MapSet, required: true

  # Openings listed day by day.
  defp day_list(assigns) do
    ~H"""
    <ol>
      <li
        :for={{day, entries} <- @days}
        data-day
        class={["agenda-monthlist__day", Date.compare(day, @today) == :lt && "agenda-day--past"]}
      >
        <p class="agenda-monthlist__date">
          <span class="font-semibold text-white">{Calendar.strftime(day, "%a")} {day.day}</span>
          <span :if={day == @today} class="text-xs text-primary">{gettext("Today")}</span>
        </p>
        <div class="flex flex-col gap-1.5">
          <.ticket_stub
            :for={%{sale: sale, phase: phase, at: at} <- entries}
            sale={sale}
            phase={phase}
            at={at}
            zone={@zone}
            bookmarked={MapSet.member?(@bookmarked, sale.id)}
          />
        </div>
      </li>
    </ol>
    """
  end

  defp parse_month(<<year::binary-size(4), "-", month::binary-size(2)>>) do
    with {y, ""} <- Integer.parse(year), {m, ""} <- Integer.parse(month), {:ok, date} <- Date.new(y, m, 1) do
      date
    else
      _ -> nil
    end
  end

  defp parse_month(_), do: nil

  defp next_month(month), do: month |> Date.end_of_month() |> Date.add(1)
  defp previous_month(month), do: month |> Date.add(-1) |> Date.beginning_of_month()
end
