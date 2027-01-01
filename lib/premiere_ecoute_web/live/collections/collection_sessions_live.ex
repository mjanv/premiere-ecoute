defmodule PremiereEcouteWeb.Collections.CollectionSessionsLive do
  @moduledoc """
  Collection sessions list LiveView.

  Displays the user's collection sessions by status, with their playlists and how far they are.
  """

  use PremiereEcouteWeb, :live_view

  alias PremiereEcoute.Collections
  alias PremiereEcoute.Collections.CollectionSession

  @impl true
  def mount(_params, _session, %{assigns: %{current_scope: scope}} = socket) do
    sessions = Collections.all_sessions_for_user(scope.user)

    socket
    |> assign(:sessions, sessions)
    |> assign(:show_delete_modal, false)
    |> assign(:session_to_delete, nil)
    |> then(fn socket -> {:ok, socket} end)
  end

  @impl true
  def handle_params(_params, _url, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("delete_session", %{"session_id" => session_id}, socket) do
    socket
    |> assign(:show_delete_modal, true)
    |> assign(:session_to_delete, String.to_integer(session_id))
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_event("cancel_delete", _params, socket) do
    socket
    |> assign(:show_delete_modal, false)
    |> assign(:session_to_delete, nil)
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_event("confirm_delete", _params, %{assigns: %{session_to_delete: session_id}} = socket) do
    session = Collections.get_session(session_id)

    socket =
      case Collections.delete_session(session) do
        {:ok, deleted} ->
          socket
          |> assign(:sessions, Enum.reject(socket.assigns.sessions, &(&1.id == deleted.id)))
          |> put_flash(:info, gettext("Collection deleted successfully"))

        {:error, _} ->
          put_flash(socket, :error, gettext("Failed to delete collection"))
      end

    socket
    |> assign(:show_delete_modal, false)
    |> assign(:session_to_delete, nil)
    |> then(fn socket -> {:noreply, socket} end)
  end

  # What is open first, as it is what one comes back to
  defp groups(sessions) do
    [
      {gettext("In progress"), Enum.filter(sessions, &(&1.status == :active))},
      {gettext("To start"), Enum.filter(sessions, &(&1.status == :pending))},
      {gettext("Finished"), Enum.filter(sessions, &(&1.status == :completed))}
    ]
    |> Enum.reject(fn {_title, sessions} -> sessions == [] end)
  end

  defp action(:active), do: gettext("Resume")
  defp action(:pending), do: gettext("Start")
  defp action(:completed), do: gettext("View")

  # A name says nothing of the origin playlist, the title of an unnamed collection already does
  defp subtitle(%{name: nil} = session), do: gettext("to %{playlist}", playlist: session.destination_playlist.title)

  defp subtitle(session) do
    gettext("%{origin} to %{destination}",
      origin: session.origin_playlist.title,
      destination: session.destination_playlist.title
    )
  end

  # The library does not always know how many tracks a playlist has
  defp total(session), do: session.origin_playlist.track_count || 0

  # How many tracks have been reviewed
  defp decided(session), do: length(session.kept) + length(session.rejected) + length(session.skipped)
end
