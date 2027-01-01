defmodule PremiereEcouteWeb.Sessions.PublicPlanningLive do
  @moduledoc """
  The planning of a streamer as anyone sees it, once its streamer made it public: the month, and the next albums. Nothing in it can be changed.

  What only matters to the streamer stays out of it: who suggested an album, what was not streamed, and the warnings on the releases.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Sessions.Components.BacklogComponents

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcouteWeb.Months

  @impl true
  def mount(%{"username" => username}, _session, socket) do
    case Backlog.get_public_planner(username) do
      nil ->
        {:ok, leave(socket)}

      streamer ->
        if connected?(socket), do: Backlog.subscribe(streamer.id)
        {:ok, load(socket, streamer)}
    end
  end

  @impl true
  def handle_params(params, _uri, %{assigns: %{today: today}} = socket) do
    {:noreply, assign(socket, :month, Months.parse(params["month"]) || Date.beginning_of_month(today))}
  end

  # The days are those of the streamer
  defp load(socket, streamer) do
    timezone = Accounts.profile(streamer, [:timezone], "UTC")
    today = today(timezone)
    picks = Backlog.public_planning(streamer)
    days = Backlog.by_day(picks, timezone)

    socket
    |> assign(streamer: streamer, today: today, days: days)
    |> assign(:upcoming, Enum.filter(picks, &(Backlog.state(&1) != :done)))
    |> assign(:page_title, gettext("Planning of %{name}", name: streamer.username))
  end

  defp leave(socket), do: socket |> put_flash(:error, gettext("Planning not found")) |> redirect(to: ~p"/")

  @impl true
  def handle_event("navigate", %{"direction" => direction}, %{assigns: %{month: month}} = socket) do
    month = if direction == "next", do: Months.next(month), else: Months.previous(month)
    {:noreply, push_patch(socket, to: month_path(socket, month))}
  end

  def handle_event("today", _params, socket), do: {:noreply, push_patch(socket, to: month_path(socket, socket.assigns.today))}

  @impl true
  def handle_info(:backlog_changed, %{assigns: %{streamer: %{username: username}}} = socket) do
    case Backlog.get_public_planner(username) do
      nil -> {:noreply, leave(socket)}
      streamer -> {:noreply, load(socket, streamer)}
    end
  end

  defp month_path(%{assigns: %{streamer: streamer}}, month),
    do: ~p"/sessions/#{streamer.username}/planning?#{[month: Months.to_param(month)]}"

  # With this scheme, a calendar app subscribes to the address instead of reading it once
  defp webcal(%{username: username}) do
    %URI{} = uri = URI.parse(url(~p"/sessions/#{username}/planning.ics"))
    {:webcal, "//#{uri.authority}#{uri.path}"}
  end

  defp google_url(streamer) do
    {scheme, address} = webcal(streamer)
    "https://calendar.google.com/calendar/r?" <> URI.encode_query(cid: "#{scheme}:#{address}")
  end

  defp label(pick), do: "#{pick_title(pick)} · #{pick_subtitle(pick)}"
end
