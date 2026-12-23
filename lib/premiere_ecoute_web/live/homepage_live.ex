defmodule PremiereEcouteWeb.HomepageLive do
  @moduledoc """
  Public homepage LiveView.

  Displays the landing page for non-authenticated users and redirects authenticated users to their home dashboard.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Components.Header, only: [record: 1]
  import PremiereEcouteWeb.Components.PreviewPlayer

  alias PremiereEcoute.Sessions
  alias PremiereEcoute.Wrapped
  alias PremiereEcouteWeb.Components.Images

  @impl true
  def mount(_params, _session, socket) do
    if socket.assigns[:current_scope] && socket.assigns.current_scope.user do
      {:ok, redirect(socket, to: "/home")}
    else
      {:ok, socket |> clear_login_flash() |> assign(:albums, albums())}
    end
  end

  @impl true
  def handle_params(_params, _url, socket) do
    {:noreply, socket}
  end

  # A click on a cover of the wall. Anyone can send this event: only the albums of the wall are looked up
  @impl true
  def handle_event("listen", %{"key" => id}, socket) do
    tracks = if Enum.any?(socket.assigns.albums, &(&1.id == id)), do: Wrapped.listen_album(id), else: []
    {:reply, %{tracks: tracks}, socket}
  end

  # Protected pages send visitors here with "You must log in…" or "You must be a streamer…", which is useless above the
  # login buttons. The other errors, such as a failed Twitch login, are shown.
  defp clear_login_flash(socket) do
    case Phoenix.Flash.get(socket.assigns.flash, :error) do
      "You must " <> _ -> clear_flash(socket, :error)
      _ -> socket
    end
  end

  # The albums of the wall
  defp albums, do: Enum.map(Sessions.latest_albums(), &%{id: &1.id, cover_url: Images.proxy_url(&1.cover_url)})

  # The mark of Twitch
  defp twitch(assigns) do
    ~H"""
    <svg class="homepage-twitch" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true">
      <path d="M11.571 4.714h1.715v5.143H11.57zm4.715 0H18v5.143h-1.714zM6 0L1.714 4.286v15.428h5.143V24l4.286-4.286h3.428L22.286 12V0zm14.571 11.143l-3.428 3.428h-3.429l-3 3v-3H6.857V1.714h13.714Z" />
    </svg>
    """
  end
end
