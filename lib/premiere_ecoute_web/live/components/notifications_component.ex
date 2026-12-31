defmodule PremiereEcouteWeb.Live.Components.NotificationsComponent do
  @moduledoc """
  Live component rendering the notification bell and dropdown in the header.

  Loads unread notifications from DB on mount, subscribes to `"user:id"` PubSub
  for live updates, and handles mark-as-read actions.
  """

  use PremiereEcouteWeb, :live_component

  alias PremiereEcoute.Notifications

  @impl true
  def mount(socket) do
    {:ok, assign(socket, notifications: [], open: false)}
  end

  @impl true
  def update(%{incoming: {:user_notification, record, _rendered}}, socket) do
    {:ok, update(socket, :notifications, &[record | &1])}
  end

  def update(%{current_user: user} = assigns, socket) do
    notifications = Notifications.list_unread(user)

    {:ok,
     socket
     |> assign(assigns)
     |> assign(notifications: notifications)}
  end

  @impl true
  def handle_event("toggle", _params, socket) do
    {:noreply, update(socket, :open, &(!&1))}
  end

  def handle_event("close", _params, socket) do
    {:noreply, assign(socket, open: false)}
  end

  def handle_event("mark_all_read", _params, socket) do
    Notifications.mark_all_read(socket.assigns.current_user)
    {:noreply, assign(socket, notifications: [])}
  end

  def handle_event("mark_read", %{"id" => id}, socket) do
    id = String.to_integer(id)

    case Enum.find(socket.assigns.notifications, &(&1.id == id)) do
      nil ->
        {:noreply, socket}

      notification ->
        Notifications.mark_read(notification)
        notifications = Enum.reject(socket.assigns.notifications, &(&1.id == id))
        {:noreply, assign(socket, notifications: notifications)}
    end
  end

  defp notification_icon_bg("check-circle"), do: "bg-green-500/20"
  defp notification_icon_bg("heart"), do: "bg-pink-500/20"
  defp notification_icon_bg(_), do: "bg-red-500/20"

  defp notification_icon_color("check-circle"), do: "text-green-400"
  defp notification_icon_color("heart"), do: "text-pink-400"
  defp notification_icon_color(_), do: "text-red-400"

  defp notification_icon_path("check-circle"), do: "M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z"

  defp notification_icon_path("heart"),
    do:
      "M4.318 6.318a4.5 4.5 0 000 6.364L12 20.364l7.682-7.682a4.5 4.5 0 00-6.364-6.364L12 7.636l-1.318-1.318a4.5 4.5 0 00-6.364 0z"

  defp notification_icon_path(_),
    do:
      "M12 9v2m0 4h.01m-6.938 4h13.856c1.54 0 2.502-1.667 1.732-3L13.732 4c-.77-1.333-2.694-1.333-3.464 0L3.34 16c-.77 1.333.192 3 1.732 3z"

  defp render_notification(notification) do
    case Notifications.get_type(notification.type) do
      {:ok, type_module} -> type_module.render(notification.data)
      :error -> %{title: notification.type, body: "", icon: "hero-bell", path: nil}
    end
  end

  defp unread_count(notifications), do: length(notifications)

  @impl true
  def render(assigns) do
    ~H"""
    <div class="relative" id={@id} phx-target={@myself}>
      <!-- Bell button -->
      <button
        phx-click="toggle"
        phx-target={@myself}
        class="header-tool"
        aria-label={gettext("Notifications")}
      >
        <.pixel_icon name="bell" />
        <span
          :if={unread_count(@notifications) > 0}
          class="absolute top-0.5 right-0.5 grid place-items-center min-w-4 h-4 text-xs leading-none font-bold"
          style="background: var(--pixel-pink); color: var(--pixel-cream);"
        >
          {min(unread_count(@notifications), 9)}
        </span>
      </button>

      <!-- Dropdown -->
      <%= if @open do %>
        <!-- Click-away overlay -->
        <div class="fixed inset-0 z-40" phx-click="close" phx-target={@myself}></div>

        <div class="header-menu header-menu-wide pixel-lilac">
          <!-- List -->
          <div class="overflow-y-auto max-h-80">
            <%= if @notifications == [] do %>
              <p class="header-menu-empty">{gettext("No unread notifications")}</p>
            <% else %>
              <%= for notification <- @notifications do %>
                <% rendered = render_notification(notification) %>
                <div class="relative flex items-start gap-3 px-4 py-3 header-menu-row">
                  <a
                    href={rendered.path || "#"}
                    target={Map.get(rendered, :target)}
                    rel={if Map.get(rendered, :target) == "_blank", do: "noopener noreferrer"}
                    phx-click="mark_read"
                    phx-value-id={notification.id}
                    phx-target={@myself}
                    class="absolute inset-0"
                  />
                  <!-- Icon -->
                  <div class={"flex-shrink-0 w-8 h-8 rounded-full flex items-center justify-center mt-0.5 relative z-10 pointer-events-none #{notification_icon_bg(rendered.icon)}"}>
                    <svg
                      class={"w-4 h-4 #{notification_icon_color(rendered.icon)}"}
                      fill="none"
                      stroke="currentColor"
                      viewBox="0 0 24 24"
                    >
                      <path
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        stroke-width="2"
                        d={notification_icon_path(rendered.icon)}
                      />
                    </svg>
                  </div>
                  <!-- Content -->
                  <div class="flex-1 min-w-0 relative z-10 pointer-events-none">
                    <p class="text-sm font-medium text-white break-words">{rendered.title}</p>
                    <p class="text-xs text-gray-400 mt-0.5 break-words">{rendered.body}</p>
                  </div>
                  <!-- Dismiss button -->
                  <button
                    phx-click="mark_read"
                    phx-value-id={notification.id}
                    phx-target={@myself}
                    class="flex-shrink-0 text-gray-600 hover:text-gray-300 transition-colors mt-0.5 relative z-10"
                    aria-label="Dismiss"
                  >
                    <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                      <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
                    </svg>
                  </button>
                </div>
              <% end %>
            <% end %>
          </div>

          <button
            :if={@notifications != []}
            type="button"
            phx-click="mark_all_read"
            phx-target={@myself}
            class="header-menu-item"
          >
            {gettext("Mark all read")}
          </button>
        </div>
      <% end %>
    </div>
    """
  end
end
