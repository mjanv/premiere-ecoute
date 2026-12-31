defmodule PremiereEcouteWeb.Sessions.Retrospective.StreamerLive do
  @moduledoc """
  LiveView for the streamer dashboard showing albums listened in time periods as a cover wall.
  """

  use PremiereEcouteWeb, :live_view

  on_mount {PremiereEcouteWeb.UserAuth, :streamer}

  alias Phoenix.LiveView.AsyncResult
  alias PremiereEcoute.Sessions
  alias PremiereEcoute.Sessions.ListeningSession

  import PremiereEcouteWeb.Retrospective.PeriodHelpers

  @impl true
  def mount(_params, _session, socket) do
    # The month of the last session, not one still empty
    current_date = Sessions.last_session_at(socket.assigns.current_scope.user) || DateTime.utc_now()

    socket =
      socket
      |> assign(:current_user, socket.assigns.current_scope.user)
      |> assign(:selected_period, :month)
      |> assign(:selected_year, current_date.year)
      |> assign(:selected_month, current_date.month)
      |> assign(:years_available, get_available_years())
      |> assign(:selected_source, :album)
      |> assign(:selected_sort, :date)

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _url, socket) do
    period =
      case params["period"] do
        "month" -> :month
        "year" -> :year
        _ -> socket.assigns.selected_period
      end

    source =
      case params["source"] do
        "track" -> :track
        "album" -> :album
        "playlist" -> :playlist
        "clip" -> :clip
        _ -> socket.assigns.selected_source
      end

    sort =
      case params["sort"] do
        "score" -> :score
        "date" -> :date
        _ -> socket.assigns.selected_sort
      end

    year = parse_year(params["year"]) || socket.assigns.selected_year
    month = parse_month(params["month"]) || socket.assigns.selected_month

    socket = assign(socket, :selected_period, period)
    socket = assign(socket, :selected_year, year)
    socket = assign(socket, :selected_month, month)
    socket = assign(socket, :selected_source, source)
    socket = assign(socket, :selected_sort, sort)

    user = socket.assigns.current_user

    socket
    |> assign(:albums_data, AsyncResult.loading())
    |> assign_async(:albums_data, fn ->
      items =
        case source do
          :album -> user |> Sessions.get_albums_by_period(period, %{year: year, month: month}) |> once_per_album()
          :track -> Sessions.get_singles_by_period(user, period, %{year: year, month: month, sort: sort})
          :playlist -> Sessions.get_playlists_by_period(user, period, %{year: year, month: month})
          :clip -> Sessions.get_clips_by_period(user, period, %{year: year, month: month})
        end

      {:ok, %{albums_data: %{source: source, items: items}}}
    end)
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_event("change_period", %{"period" => period_str, "year" => year_str, "month" => month_str}, socket) do
    period = String.to_existing_atom(period_str)
    {year, ""} = Integer.parse(year_str)
    {month, ""} = Integer.parse(month_str)

    url_params = build_params(period, year, month) |> Map.put("source", socket.assigns.selected_source)
    {:noreply, push_patch(socket, to: ~p"/sessions/retrospective?#{url_params}")}
  end

  @impl true
  def handle_event("change_source", %{"source" => source_str}, socket) do
    source = String.to_existing_atom(source_str)

    url_params =
      build_params(socket.assigns.selected_period, socket.assigns.selected_year, socket.assigns.selected_month)
      |> Map.put("source", source)

    {:noreply, push_patch(socket, to: ~p"/sessions/retrospective?#{url_params}")}
  end

  @impl true
  def handle_event("change_sort", %{"sort" => sort_str}, socket) do
    sort = String.to_existing_atom(sort_str)

    url_params =
      build_params(socket.assigns.selected_period, socket.assigns.selected_year, socket.assigns.selected_month)
      |> Map.put("source", socket.assigns.selected_source)
      |> Map.put("sort", sort)

    {:noreply, push_patch(socket, to: ~p"/sessions/retrospective?#{url_params}")}
  end

  @impl true
  def handle_event("navigate", %{"direction" => direction}, socket) do
    current_date = Date.new!(socket.assigns.selected_year, socket.assigns.selected_month, 1)

    new_date =
      case {direction, socket.assigns.selected_period} do
        {"previous", :month} -> current_date |> Date.add(-1) |> Date.beginning_of_month()
        {"next", :month} -> current_date |> Date.end_of_month() |> Date.add(1)
        {"previous", :year} -> Date.add(current_date, -365)
        {"next", :year} -> Date.add(current_date, 365)
      end

    params =
      build_params(socket.assigns.selected_period, new_date.year, new_date.month)
      |> Map.put("source", socket.assigns.selected_source)

    {:noreply, push_patch(socket, to: ~p"/sessions/retrospective?#{params}")}
  end

  @impl true
  def handle_event("toggle_period", _params, socket) do
    new_period = if socket.assigns.selected_period == :month, do: :year, else: :month

    params =
      build_params(new_period, socket.assigns.selected_year, socket.assigns.selected_month)
      |> Map.put("source", socket.assigns.selected_source)

    {:noreply, push_patch(socket, to: ~p"/sessions/retrospective?#{params}")}
  end

  # A session without votes has a report without a score, or no report
  defp score(%{report: %{session_summary: %{"viewer_score" => score}}}), do: score
  defp score(_item), do: nil

  defp submitter(%{session: %{source: :track} = session}), do: ListeningSession.submitter(session)
  defp submitter(_item), do: nil

  defp empty(:album), do: %{title: gettext("No Albums Found"), description: gettext("No albums listened during this period")}
  defp empty(:track), do: %{title: gettext("No Tracks Found"), description: gettext("No tracks listened during this period")}

  defp empty(:playlist),
    do: %{title: gettext("No Playlists Found"), description: gettext("No playlists listened during this period")}

  defp empty(:clip), do: %{title: gettext("No Clips Found"), description: gettext("No clips listened during this period")}
end
