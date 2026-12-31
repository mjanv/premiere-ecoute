defmodule PremiereEcouteWeb.Wantlist.WantlistLive do
  @moduledoc """
  Wantlist management page.

  Displays all items saved in the current user's wantlist, grouped by type
  (albums, tracks, artists). Allows removing individual items.
  """

  use PremiereEcouteWeb, :live_view

  use Gettext, backend: PremiereEcoute.Gettext

  alias PremiereEcoute.Wantlists

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user
    wantlist = Wantlists.get_wantlist(user.id)
    items = if wantlist, do: wantlist.items, else: []

    {:ok,
     socket
     |> assign(:view, :grid)
     |> assign(:provider, :spotify)
     |> assign_items(items)}
  end

  @impl true
  def handle_params(_params, _url, socket), do: {:noreply, socket}

  @impl true
  def handle_event("set_view", %{"mode" => mode}, socket) when mode in ["grid", "list"] do
    {:noreply, assign(socket, :view, String.to_existing_atom(mode))}
  end

  @impl true
  def handle_event("set_provider", %{"name" => name}, socket) when name in ["spotify", "deezer", "tidal"] do
    {:noreply, assign(socket, :provider, String.to_existing_atom(name))}
  end

  @impl true
  def handle_event("remove_item", %{"id" => id}, socket) do
    user = socket.assigns.current_scope.user
    item_id = String.to_integer(id)

    case Wantlists.remove_item(user.id, item_id) do
      {:ok, _} ->
        remaining = Enum.reject(socket.assigns.items, &(&1.id == item_id))

        {:noreply,
         socket
         |> assign_items(remaining)
         |> put_flash(:info, gettext("Item removed from wantlist"))}

      {:error, :not_found} ->
        {:noreply, put_flash(socket, :error, gettext("Item not found"))}
    end
  end

  attr :item_id, :integer, required: true
  attr :name, :string, required: true
  attr :subtitle, :string, default: nil
  attr :cover_url, :string, default: nil
  attr :navigate, :string, required: true
  attr :provider_url, :string, default: nil
  attr :provider, :atom, required: true
  attr :view, :atom, required: true

  @doc """
  Renders a wantlist item as a card in grid view and as a row in list view.
  """
  @spec wantlist_media_card(map()) :: Phoenix.LiveView.Rendered.t()
  def wantlist_media_card(%{view: :grid} = assigns) do
    ~H"""
    <div class="board group relative overflow-hidden">
      <.link navigate={@navigate} class="block">
        <%= if @cover_url do %>
          <.cover src={@cover_url} alt={@name} class="w-full aspect-square object-cover" />
        <% else %>
          <div class="w-full aspect-square bg-gradient-to-br from-indigo-900 to-purple-900 flex items-center justify-center">
            <svg class="w-10 h-10 text-white/30" fill="currentColor" viewBox="0 0 20 20">
              <path d="M18 3a1 1 0 00-1.196-.98L3 6.687a1 1 0 000 1.838l4.49 1.497L9.5 14.75a1 1 0 001.838 0L15.014 10H18a1 1 0 001-1V4a1 1 0 00-1-1z" />
            </svg>
          </div>
        <% end %>
        <div class="px-3 py-2">
          <p class="text-white text-sm font-semibold truncate">{@name}</p>
          <p class="text-slate-400 text-xs truncate">{@subtitle}</p>
        </div>
      </.link>
      <%= if @provider_url do %>
        <a
          href={@provider_url}
          target="_blank"
          rel="noopener"
          class="absolute bottom-10 left-2 w-7 h-7 rounded-full bg-black/60 hover:bg-black/80 flex items-center justify-center opacity-0 group-hover:opacity-100 transition-all"
          title={to_string(@provider)}
        >
          <.provider_icon provider={@provider} class="w-3.5 h-3.5 text-white" />
        </a>
      <% end %>
      <button
        phx-click="remove_item"
        phx-value-id={@item_id}
        data-confirm={gettext("Remove from wantlist?")}
        class="absolute top-2 right-2 w-7 h-7 rounded-full bg-black/60 hover:bg-red-900/70 flex items-center justify-center opacity-0 group-hover:opacity-100 transition-all"
        title={gettext("Remove")}
      >
        <svg class="w-3.5 h-3.5 text-white" fill="none" stroke="currentColor" viewBox="0 0 24 24">
          <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
        </svg>
      </button>
    </div>
    """
  end

  def wantlist_media_card(%{view: :list} = assigns) do
    ~H"""
    <div class="board group flex items-center gap-4 px-4 py-3">
      <.link navigate={@navigate} class="flex items-center gap-4 flex-1 min-w-0">
        <%= if @cover_url do %>
          <.cover src={@cover_url} alt={@name} class="w-10 h-10 rounded object-cover shrink-0" />
        <% else %>
          <div class="w-10 h-10 rounded bg-gradient-to-br from-indigo-900 to-purple-900 shrink-0 flex items-center justify-center">
            <svg class="w-4 h-4 text-white/30" fill="currentColor" viewBox="0 0 20 20">
              <path d="M18 3a1 1 0 00-1.196-.98L3 6.687a1 1 0 000 1.838l4.49 1.497L9.5 14.75a1 1 0 001.838 0L15.014 10H18a1 1 0 001-1V4a1 1 0 00-1-1z" />
            </svg>
          </div>
        <% end %>
        <div class="min-w-0">
          <p class="text-white text-sm font-medium truncate">{@name}</p>
          <p class="text-slate-400 text-xs truncate">{@subtitle}</p>
        </div>
      </.link>
      <%= if @provider_url do %>
        <a
          href={@provider_url}
          target="_blank"
          rel="noopener"
          class="shrink-0 w-7 h-7 rounded-full bg-white/5 hover:bg-white/15 flex items-center justify-center opacity-0 group-hover:opacity-100 transition-all"
          title={to_string(@provider)}
        >
          <.provider_icon provider={@provider} class="w-3.5 h-3.5 text-slate-300" />
        </a>
      <% end %>
      <button
        phx-click="remove_item"
        phx-value-id={@item_id}
        data-confirm={gettext("Remove from wantlist?")}
        class="shrink-0 w-7 h-7 rounded-full hover:bg-red-900/50 flex items-center justify-center opacity-0 group-hover:opacity-100 transition-all"
        title={gettext("Remove")}
      >
        <svg class="w-3.5 h-3.5 text-slate-500 hover:text-red-400" fill="none" stroke="currentColor" viewBox="0 0 24 24">
          <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
        </svg>
      </button>
    </div>
    """
  end

  defp assign_items(socket, items) do
    album_items = Enum.filter(items, &(&1.type == :album))
    track_items = Enum.filter(items, &(&1.type == :track))
    artist_items = Enum.filter(items, &(&1.type == :artist))

    socket
    |> assign(:items, items)
    |> assign(:album_items, album_items)
    |> assign(:album_count, length(album_items))
    |> assign(:track_items, track_items)
    |> assign(:track_count, length(track_items))
    |> assign(:artist_items, artist_items)
    |> assign(:artist_count, length(artist_items))
  end
end
