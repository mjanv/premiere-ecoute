defmodule PremiereEcouteWeb.Sessions.PlanningLive do
  @moduledoc """
  The planning of a streamer: the month with the albums on their day, and the backlog beside it, to drag onto the days.

  The month is in the address, with what is open over the page: `entry` with the identifier of an album, `edit` to change it, `day` to choose
  an album for a day, `add` for a new one, and `share` to make the planning public.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Sessions.Components.BacklogComponents

  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.Backlog.Entry
  alias PremiereEcoute.Sessions.Backlog.Release
  alias PremiereEcouteWeb.Months
  alias PremiereEcouteWeb.Sessions.Components.EntryDetailsComponent
  alias PremiereEcouteWeb.Sessions.Components.EntryFormComponent

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user
    if Backlog.enabled?(user), do: {:ok, open(socket, user)}, else: {:ok, redirect(socket, to: ~p"/sessions")}
  end

  defp open(socket, user) do
    if connected?(socket), do: Backlog.subscribe(user.id)
    timezone = timezone(socket)

    socket
    |> assign(user: user, timezone: timezone, today: today(timezone))
    |> load()
  end

  @impl true
  def handle_params(params, _uri, %{assigns: %{today: today}} = socket) do
    socket
    |> assign(:month, Months.parse(params["month"]) || Date.beginning_of_month(today))
    |> assign(:sharing, Map.has_key?(params, "share"))
    |> assign(:day, coming_day(params["day"], today))
    |> assign(adding: Map.has_key?(params, "add"), editing: Map.has_key?(params, "edit"), entry_id: params["entry"])
    |> assign_entry()
    |> then(fn socket -> {:noreply, socket} end)
  end

  defp load(%{assigns: %{user: user, timezone: timezone, today: today}} = socket) do
    picks = Backlog.list_for_user(user.id)
    {missed, others} = Enum.split_with(picks, &Backlog.missed?(&1, today))
    waiting = Enum.filter(others, &(is_nil(&1.planned_on) and Backlog.state(&1) != :done))
    {ready, coming} = Enum.split_with(waiting, &(Backlog.state(&1) == :ready))

    socket
    |> assign(:picks, picks)
    |> assign(:missed, Enum.sort_by(missed, & &1.planned_on, {:desc, Date}))
    |> assign(:ready, ready)
    |> assign(:coming, Enum.sort_by(coming, &Release.sort_key(Entry.release(&1))))
    |> assign(:planned_count, Enum.count(others, &(&1.planned_on && Backlog.state(&1) != :done)))
    |> assign(:days, Backlog.by_day(picks, timezone))
  end

  defp assign_entry(%{assigns: %{picks: picks, entry_id: id}} = socket) do
    assign(socket, :entry, Enum.find(picks, &(to_string(&1.id) == id)))
  end

  defp coming_day(text, today) do
    with text when is_binary(text) <- text,
         {:ok, day} <- Date.from_iso8601(text),
         true <- Date.compare(day, today) != :lt do
      day
    else
      _ -> nil
    end
  end

  @impl true
  def handle_event("navigate", %{"direction" => direction}, %{assigns: %{month: month}} = socket) do
    month = if direction == "next", do: Months.next(month), else: Months.previous(month)
    {:noreply, push_patch(socket, to: planning_path(month))}
  end

  def handle_event("today", _params, socket), do: {:noreply, push_patch(socket, to: planning_path(socket.assigns.today))}

  def handle_event("plan", %{"id" => id, "date" => nil}, socket), do: {:noreply, plan(socket, id, nil)}

  def handle_event("plan", %{"id" => id, "date" => date} = params, socket) do
    case coming_day(date, socket.assigns.today) do
      nil -> {:noreply, socket}
      day -> {:noreply, plan(socket, id, day, before: integer(params["before"]))}
    end
  end

  def handle_event("pick_for_day", %{"id" => id}, %{assigns: %{day: %Date{} = day}} = socket) do
    {:noreply, socket |> plan(id, day) |> push_patch(to: planning_path(day))}
  end

  def handle_event("remove", %{"id" => id}, socket) do
    with id when is_integer(id) <- integer(id), do: Backlog.remove_entry(socket.assigns.user.id, id)
    {:noreply, socket}
  end

  def handle_event("toggle_public", _params, %{assigns: %{user: user}} = socket) do
    case Backlog.publish_planning(user, !Backlog.planning_public?(user)) do
      {:ok, user} -> {:noreply, assign(socket, :user, user)}
      {:error, _changeset} -> {:noreply, socket}
    end
  end

  # What changed comes back with `:backlog_changed`
  defp plan(%{assigns: %{user: user}} = socket, id, day, opts \\ []) do
    with id when is_integer(id) <- integer(id), do: Backlog.plan_entry(user.id, id, day, opts)
    socket
  end

  defp integer(text) do
    case Integer.parse(to_string(text)) do
      {number, ""} -> number
      _ -> nil
    end
  end

  @impl true
  def handle_info(:backlog_changed, socket), do: {:noreply, socket |> load() |> assign_entry()}

  def handle_info({:pick_linked, pick}, socket),
    do: {:noreply, push_patch(socket, to: planning_path(socket.assigns.month, entry: pick.id))}

  defp planning_path(month, params \\ []), do: ~p"/sessions/backlog/planning?#{[month: Months.to_param(month)] ++ params}"

  # The days of a phone: those with an album, and the current one
  defp listed_days(days, month, today) do
    for day <- Date.range(month, Date.end_of_month(month)),
        picks = Map.get(days, day, []),
        picks != [] or day == today,
        do: {day, picks}
  end

  defp tooltip(pick), do: Enum.join([pick_title(pick), pick_subtitle(pick) | warning_labels(pick)], " · ")

  attr :pick, :any, required: true
  attr :month, :any, required: true
  attr :shared, :boolean, required: true, doc: "whether its day has other albums: its cover is small, and so are the dots"

  # An album on its day. Once it is done, it no longer moves
  defp month_item(assigns) do
    assigns = assign(assigns, :done, Backlog.state(assigns.pick) == :done)

    ~H"""
    <.link
      patch={planning_path(@month, entry: @pick.id)}
      class={["month-item pixel-sky", Backlog.warnings(@pick) != [] && "month-item-warning"]}
      title={tooltip(@pick)}
      aria-label={tooltip(@pick)}
      data-pick={!@done && @pick.id}
      data-from={released_by(@pick)}
      draggable={to_string(!@done)}
    >
      <.pixel_picture id={"month-cover-#{@pick.id}"} src={@pick.cover_url} colors dot={if @shared, do: 1, else: 2} />
    </.link>
    """
  end

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :picks, :list, required: true
  attr :month, :any, required: true
  attr :prefix, :string, default: "side"
  slot :tool

  defp side(assigns) do
    ~H"""
    <section :if={@picks != []} id={@id}>
      <.board_title title={@title} count={length(@picks)} />
      <.board_list palette="sky">
        <.board_row
          :for={pick <- @picks}
          id={"#{@prefix}-#{pick.id}"}
          title={pick_title(pick)}
          subtitle={side_subtitle(pick)}
          cover={pick.cover_url}
          patch={planning_path(@month, entry: pick.id)}
          data-pick={pick.id}
          data-from={released_by(pick)}
          draggable="true"
        >
          <div :if={@tool != []} class="relative z-1 flex gap-2 pb-3">{render_slot(@tool, pick)}</div>
        </.board_row>
      </.board_list>
    </section>
    """
  end

  defp side_subtitle(pick) do
    if Backlog.state(pick) == :ready, do: pick_subtitle(pick), else: "#{pick_subtitle(pick)} · #{release_label(pick)}"
  end
end
