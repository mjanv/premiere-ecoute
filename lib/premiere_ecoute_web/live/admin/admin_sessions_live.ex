defmodule PremiereEcouteWeb.Admin.AdminSessionsLive do
  @moduledoc """
  Admin listening sessions management LiveView.

  Provides paginated session listing with detailed modal view, deletion functionality with confirmation, session status tracking, and session/vote statistics for administrators.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Admin.Pagination, only: [pagination_range: 2]

  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.Scores.Vote

  @doc """
  Initializes admin sessions page with paginated list and statistics.

  Loads first page of listening sessions with default pagination, calculates session status distribution and vote statistics, and initializes modal states for detail viewing and deletion confirmation.
  """
  @impl true
  def mount(_params, _session, socket) do
    socket
    |> assign(:search, "")
    |> assign(:page, ListeningSession.list_for_admin("", 1, 10))
    |> assign(:session_stats, session_stats())
    |> assign(:selected_session, nil)
    |> assign(:show_modal, false)
    |> assign(:show_delete_modal, false)
    |> assign(:session_to_delete, nil)
    |> then(fn socket -> {:ok, socket} end)
  end

  @doc """
  Updates pagination based on URL parameters.

  Parses page number and page size from URL parameters and reloads session list with requested pagination settings.
  """
  @impl true
  def handle_params(params, _url, socket) do
    page_number = String.to_integer(params["page"] || "1")
    page_size = String.to_integer(params["per_page"] || "10")

    socket
    |> assign(:page, ListeningSession.list_for_admin(socket.assigns.search, page_number, page_size))
    |> then(fn socket -> {:noreply, socket} end)
  end

  @doc """
  Handles session management events for modal display and deletion.

  Opens detail modal for selected session, closes modals, initiates deletion with confirmation dialog, or confirms and executes session deletion with list refresh and appropriate flash messages.
  """
  @impl true
  def handle_event("search", %{"search" => search}, %{assigns: %{page: page}} = socket) do
    socket
    |> assign(:search, search)
    |> assign(:page, ListeningSession.list_for_admin(search, 1, page.page_size))
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("show_session_modal", %{"session_id" => session_id}, socket) do
    socket
    |> assign(:selected_session, ListeningSession.get(session_id))
    |> assign(:show_modal, true)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("close_modal", _params, socket) do
    socket
    |> assign(:selected_session, nil)
    |> assign(:show_modal, false)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("delete_session", %{"session_id" => session_id}, socket) do
    session = ListeningSession.get(session_id)

    socket
    |> assign(:session_to_delete, session)
    |> assign(:show_delete_modal, true)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("close_delete_modal", _params, socket) do
    socket
    |> assign(:session_to_delete, nil)
    |> assign(:show_delete_modal, false)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("confirm_delete_session", _params, socket) do
    current_page = socket.assigns.page
    session = socket.assigns.session_to_delete
    search = socket.assigns.search

    session
    |> ListeningSession.delete()
    |> case do
      {:ok, _deleted_session} ->
        socket
        |> assign(:page, ListeningSession.list_for_admin(search, current_page.page_number, current_page.page_size))
        |> assign(:session_to_delete, nil)
        |> assign(:show_delete_modal, false)
        |> put_flash(:info, gettext("Session deleted successfully"))

      {:error, _changeset} ->
        socket
        |> assign(:session_to_delete, nil)
        |> assign(:show_delete_modal, false)
        |> put_flash(:error, gettext("Failed to delete session"))
    end
    |> then(fn socket -> {:noreply, socket} end)
  end

  defp status_class(:preparing), do: "board-label board-label-warning"
  defp status_class(:active), do: "board-label board-label-success"
  defp status_class(:stopped), do: "board-label"
  defp status_class(_), do: "board-label"

  defp status_text(:preparing), do: gettext("Preparing")
  defp status_text(:active), do: gettext("Active")
  defp status_text(:stopped), do: gettext("Stopped")
  defp status_text(_), do: gettext("Unknown")

  defp session_stats do
    status_counts = ListeningSession.count_by_status()
    total_votes = Vote.count(:id)
    Map.put(status_counts, :total_votes, total_votes)
  end
end
