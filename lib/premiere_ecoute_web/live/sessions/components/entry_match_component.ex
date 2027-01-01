defmodule PremiereEcouteWeb.Sessions.Components.EntryMatchComponent do
  @moduledoc """
  Gives its Spotify album to an entry of the backlog: the albums that may be the one, or a link to paste.

  Sends `{:pick_linked, pick}` to its LiveView. The entry may be another one than `pick`, when its album was already in the backlog.
  """

  use PremiereEcouteWeb, :live_component

  import PremiereEcouteWeb.Sessions.Components.BacklogComponents

  alias Phoenix.LiveView.AsyncResult
  alias PremiereEcoute.Apis
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.Backlog.Services.AlbumMatch

  @impl true
  def update(%{pick: pick} = assigns, socket) do
    searched = socket.assigns[:pick] && socket.assigns.pick.id
    socket = assign(socket, assigns)

    if searched == pick.id, do: {:ok, socket}, else: {:ok, search(socket)}
  end

  defp search(%{assigns: %{pick: pick}} = socket) do
    socket
    |> assign(albums: AsyncResult.loading(), error: nil, linking: false)
    |> start_async(:candidates, fn -> AlbumMatch.candidates(pick) end)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div id="pick-match">
      <h3 class="board-title board-title-small">{gettext("Which one is it?")}</h3>

      <div :if={@albums.loading || @linking} class="flex items-center gap-3 py-3">
        <.loading_spinner size="sm" />{gettext("Searching albums...")}
      </div>

      <div :if={@albums.ok? && !@linking}>
        <p :if={@albums.result == []} class="board-soft py-2">{gettext("Not on Spotify yet, or under another name.")}</p>
        <div :if={@albums.result != []} class="max-h-72 overflow-y-auto">
          <.album_choice
            :for={album <- @albums.result}
            title={album.name}
            subtitle={album.artist}
            cover={album.cover_url}
            fact={album.release_date && Dates.date(album.release_date)}
            phx-click="choose"
            phx-value-album_id={album.album_id}
            phx-target={@myself}
          />
        </div>
      </div>

      <form id="pick-link" phx-submit="link" phx-target={@myself} class="flex items-end gap-3 mt-4">
        <div class="flex-1">
          <.input
            id="pick-link-url"
            type="text"
            name="link"
            value=""
            label={gettext("Or the link of the album on Spotify")}
            placeholder="https://open.spotify.com/album/..."
            autocomplete="off"
          />
        </div>
        <.button type="submit" variant="outline" class="mb-3">{gettext("Use")}</.button>
      </form>
      <p :if={@error} role="alert" class="board-label board-label-error whitespace-normal">{@error}</p>
    </div>
    """
  end

  @impl true
  def handle_event("choose", %{"album_id" => id}, socket) do
    case Enum.find(socket.assigns.albums.result || [], &(&1.album_id == id)) do
      nil -> {:noreply, socket}
      album -> {:noreply, link(socket, album)}
    end
  end

  def handle_event("link", %{"link" => link}, socket) do
    case AlbumMatch.album_id(link) do
      {:ok, id} ->
        {:noreply, socket |> assign(linking: true, error: nil) |> start_async(:album, fn -> Apis.spotify().get_album(id) end)}

      :error ->
        {:noreply, assign(socket, :error, gettext("This is not the link of an album on Spotify."))}
    end
  end

  @impl true
  def handle_async(:candidates, {:ok, {:ok, albums}}, socket), do: {:noreply, assign(socket, :albums, AsyncResult.ok(albums))}

  def handle_async(:candidates, _failure, socket) do
    {:noreply, assign(socket, albums: AsyncResult.ok([]), error: gettext("Search failed. Please try again."))}
  end

  def handle_async(:album, {:ok, {:ok, album}}, socket) do
    {:noreply, socket |> assign(:linking, false) |> link(AlbumMatch.to_entry(album))}
  end

  def handle_async(:album, _failure, socket) do
    {:noreply, assign(socket, linking: false, error: gettext("This album was not found on Spotify."))}
  end

  defp link(%{assigns: %{pick: pick}} = socket, album) do
    case Backlog.link_album(pick.user_id, pick.id, album) do
      {:ok, pick} ->
        send(self(), {:pick_linked, pick})
        socket

      {:error, _reason} ->
        assign(socket, :error, gettext("Could not add album"))
    end
  end
end
