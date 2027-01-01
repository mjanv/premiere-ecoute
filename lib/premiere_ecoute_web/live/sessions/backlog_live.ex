defmodule PremiereEcouteWeb.Sessions.BacklogLive do
  @moduledoc """
  The backlog of a streamer: the albums they want to listen to, in groups by what is known of their release, then those that are done.

  What is open over the page is in its address: `add`, `viewers` for their submissions, or `entry` with the identifier of an album, and `edit`
  to change it.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Sessions.Components.BacklogComponents

  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.Backlog.Entry
  alias PremiereEcoute.Sessions.Backlog.Release
  alias PremiereEcouteWeb.Sessions.Components.EntryDetailsComponent
  alias PremiereEcouteWeb.Sessions.Components.EntryFormComponent

  @path "/sessions/backlog"

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user
    if Backlog.enabled?(user), do: {:ok, open(socket, user)}, else: {:ok, redirect(socket, to: ~p"/sessions")}
  end

  defp open(socket, user) do
    if connected?(socket), do: Backlog.subscribe(user.id)

    socket
    |> assign(user: user, path: @path, filter: :all, source: :all, query: "")
    |> assign(selected: MapSet.new(), show_remove_modal: false, done_open: false)
    |> assign(:viewer_submit_url, url(~p"/sessions/#{user.username}/backlog"))
    |> assign(:today, socket |> timezone() |> today())
    |> load()
  end

  @impl true
  def handle_params(params, _uri, socket) do
    socket
    |> assign(adding: Map.has_key?(params, "add"), editing: Map.has_key?(params, "edit"), entry_id: params["entry"])
    |> assign(:managing_viewers, Map.has_key?(params, "viewers"))
    |> assign_entry()
    |> then(fn socket -> {:noreply, socket} end)
  end

  defp load(%{assigns: %{user: user}} = socket) do
    socket |> assign(:picks, Backlog.list_for_user(user.id)) |> group()
  end

  # An entry that is not in the list, or no longer, does not open
  defp assign_entry(%{assigns: %{picks: picks, entry_id: id}} = socket) do
    assign(socket, :entry, Enum.find(picks, &(to_string(&1.id) == id)))
  end

  defp group(%{assigns: %{picks: picks, filter: filter, source: source, query: query}} = socket) do
    by_state =
      picks |> Enum.filter(&(source in [:all, &1.source] and pick_matches?(&1, query))) |> Enum.group_by(&Backlog.state/1)

    shown = fn state, key -> if filter in [:all, state], do: Map.get(by_state, key, []), else: [] end

    socket
    |> assign(:groups, groups(shown.(:ready, :ready), shown.(:coming, :coming), shown.(:coming, :no_date)))
    |> assign(:done, :done |> shown.(:done) |> Enum.sort_by(& &1.session.started_at, {:desc, DateTime}))
    |> keep_selected_shown()
    |> assign(:waiting_count, Enum.count(picks, &(Backlog.state(&1) != :done)))
  end

  # What is removed is always what is seen: an entry that a filter hides is no longer ticked
  defp keep_selected_shown(%{assigns: %{selected: selected} = assigns} = socket) do
    shown = MapSet.new(waiting_shown(assigns) ++ assigns.done, & &1.id)
    assign(socket, :selected, MapSet.intersection(selected, shown))
  end

  defp waiting_shown(%{groups: groups}), do: Enum.flat_map(groups, & &1.picks)

  defp groups(ready, coming, no_date) do
    periods =
      for {period, picks} <- periods(coming),
          do: %{id: "group-#{Release.format(period)}", title: period_label(period), picks: picks}

    Enum.reject(
      [%{id: "group-ready", title: gettext("Ready to play"), picks: ready}] ++
        periods ++ [%{id: "group-no-date", title: gettext("No date"), picks: no_date}],
      &(&1.picks == [])
    )
  end

  # The albums with a known day are with those of their month
  defp periods(picks) do
    picks
    |> Enum.sort_by(&Release.sort_key(Entry.release(&1)))
    |> Enum.group_by(&period(Entry.release(&1)))
    |> Enum.sort_by(fn {period, _picks} -> Release.sort_key(period) end)
  end

  defp period({date, :day}), do: {Date.beginning_of_month(date), :month}
  defp period(release), do: release

  @impl true
  def handle_event("filter", %{"filter" => filter}, socket) when filter in ~w(all ready coming done) do
    {:noreply, socket |> assign(filter: String.to_existing_atom(filter), done_open: filter == "done") |> group()}
  end

  def handle_event("filter_source", %{"source" => source}, socket) when source in ~w(all streamer viewer) do
    {:noreply, socket |> assign(:source, String.to_existing_atom(source)) |> group()}
  end

  def handle_event("toggle_submissions", _params, %{assigns: %{user: user}} = socket) do
    case Backlog.open_submissions(user, !Backlog.submissions_open?(user)) do
      {:ok, user} -> {:noreply, assign(socket, :user, user)}
      {:error, _changeset} -> {:noreply, put_flash(socket, :error, gettext("Something went wrong. Please try again."))}
    end
  end

  def handle_event("search", %{"query" => query}, socket), do: {:noreply, socket |> assign(:query, query) |> group()}
  def handle_event("toggle_done", _params, socket), do: {:noreply, update(socket, :done_open, &(!&1))}

  def handle_event("toggle_selected", %{"id" => id}, %{assigns: %{picks: picks, selected: selected}} = socket) do
    case Enum.find(picks, &(to_string(&1.id) == id)) do
      nil -> {:noreply, socket}
      %{id: id} -> {:noreply, assign(socket, :selected, toggle(selected, id))}
    end
  end

  # Those that are done are only taken when they are in sight
  def handle_event("select_all", _params, %{assigns: %{done_open: done_open, done: done} = assigns} = socket) do
    entries = waiting_shown(assigns) ++ if(done_open, do: done, else: [])
    {:noreply, assign(socket, :selected, MapSet.new(entries, & &1.id))}
  end

  def handle_event("unselect_all", _params, socket), do: {:noreply, assign(socket, :selected, MapSet.new())}
  def handle_event("open_remove_modal", _params, socket), do: {:noreply, assign(socket, :show_remove_modal, true)}
  def handle_event("close_remove_modal", _params, socket), do: {:noreply, assign(socket, :show_remove_modal, false)}

  def handle_event("remove_selected", _params, %{assigns: %{user: user, selected: selected}} = socket) do
    count = Backlog.remove_entries(user.id, MapSet.to_list(selected))

    socket
    |> assign(selected: MapSet.new(), show_remove_modal: false)
    |> put_flash(:info, ngettext("%{count} album removed", "%{count} albums removed", count))
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_info(:backlog_changed, socket), do: {:noreply, socket |> load() |> assign_entry()}
  def handle_info({:pick_linked, pick}, socket), do: {:noreply, push_patch(socket, to: entry_path(pick))}

  defp toggle(selected, id),
    do: if(MapSet.member?(selected, id), do: MapSet.delete(selected, id), else: MapSet.put(selected, id))

  defp subtitle_with_year(%Entry{release_date: %Date{year: year}} = pick), do: "#{pick_subtitle(pick)} · #{year}"
  defp subtitle_with_year(pick), do: pick_subtitle(pick)

  defp entry_path(pick), do: "#{@path}?#{URI.encode_query(entry: pick.id)}"

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :picks, :list, required: true
  attr :today, :any, required: true
  attr :selected, :any, required: true
  slot :action

  defp pick_group(assigns) do
    ~H"""
    <section id={@id} class="mb-8">
      <.board_title title={@title} count={length(@picks)}>
        <:action :if={@action != []}>{render_slot(@action)}</:action>
      </.board_title>
      <.board_list palette="sky">
        <.pick_row :for={pick <- @picks} pick={pick} today={@today} selected={pick.id in @selected} />
      </.board_list>
    </section>
    """
  end

  defp select_all(assigns) do
    ~H"""
    <.button type="button" variant="ghost" size="sm" phx-click="select_all">{gettext("Select all")}</.button>
    """
  end

  attr :pick, :any, required: true
  attr :selected, :boolean, required: true

  defp tick(assigns) do
    ~H"""
    <label>
      <input
        type="checkbox"
        class="checkbox"
        checked={@selected}
        phx-click="toggle_selected"
        phx-value-id={@pick.id}
        aria-label={gettext("Select %{name}", name: pick_title(@pick))}
      />
    </label>
    """
  end

  attr :pick, :any, required: true
  attr :today, :any, required: true
  attr :selected, :boolean, required: true

  defp pick_row(assigns) do
    assigns = assign(assigns, :state, Backlog.state(assigns.pick))

    ~H"""
    <.board_row
      id={"pick-#{@pick.id}"}
      title={pick_title(@pick)}
      subtitle={subtitle_with_year(@pick)}
      cover={@pick.cover_url}
      patch={entry_path(@pick)}
    >
      <:lead><.tick pick={@pick} selected={@selected} /></:lead>
      <:fact>
        <.board_tag :if={suggested_by(@pick)}>{suggested_by(@pick)}</.board_tag>
        <.pick_warnings pick={@pick} />
        <span
          :if={@pick.planned_on}
          class={["board-label", if(Backlog.missed?(@pick, @today), do: "board-label-warning", else: "board-label-primary")]}
        >{planned_label(@pick, @today)}</span>
        <span :if={@state == :coming}>{release_label(@pick)}</span>
      </:fact>
      <:tool>
        <.button :if={@pick.planned_on == @today} navigate={start_path(@pick)} variant="primary">{gettext("Start")}</.button>
        <.button :if={@pick.planned_on != @today} patch={entry_path(@pick)} variant="outline">
          {if @pick.planned_on, do: gettext("Move"), else: gettext("Plan")}
        </.button>
      </:tool>
    </.board_row>
    """
  end
end
