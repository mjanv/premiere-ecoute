defmodule PremiereEcouteWeb.Sessions.Components.EntryDetailsComponent do
  @moduledoc """
  Modal of an entry of the backlog: what is known of it, its day, and what can be done with it. It goes back to `back` once closed.
  """

  use PremiereEcouteWeb, :live_component

  import PremiereEcouteWeb.Sessions.Components.BacklogComponents

  alias PremiereEcoute.Discography
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcouteWeb.Sessions.Components.EntryMatchComponent

  @impl true
  def mount(socket), do: {:ok, assign(socket, :matching, nil)}

  @impl true
  def update(assigns, socket) do
    socket = assign(socket, assigns)
    # What was not found on its day opens on the albums to choose from
    asked = if is_nil(socket.assigns.matching), do: :to_find in Backlog.warnings(assigns.pick), else: socket.assigns.matching

    {:ok, assign(socket, state: Backlog.state(assigns.pick), matching: asked and is_nil(assigns.pick.album_id))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.modal id="pick-details" show on_cancel={JS.patch(@back)} size="lg">
        <:header>{pick_title(@pick)}</:header>

        <div class="flex gap-5">
          <div class="board-cover w-32 h-32">
            <.pixel_icon name="sessions" class="w-16 h-16" />
            <.cover :if={@pick.cover_url} src={@pick.cover_url} />
          </div>
          <div class="min-w-0 flex-1 flex flex-col items-start gap-1.5">
            <span class="font-bold">{pick_subtitle(@pick)}</span>
            <span :if={@state in [:coming, :no_date]} id="pick-release">{release_label(@pick)}</span>
            <span :if={suggested_by(@pick)} class="board-soft">{suggested_by(@pick)}</span>
            <.pick_warnings :if={@state != :done} pick={@pick} />
            <span :if={@state == :done} class="board-label board-label-success">{gettext("Listened to")}</span>
          </div>
          <a
            :if={@pick.album_id}
            href={Discography.url(%Album{provider_ids: %{spotify: @pick.album_id}}, :spotify)}
            target="_blank"
            class="self-start shrink-0 text-[#1DB954] hover:brightness-125"
            title={gettext("Open in Spotify")}
            aria-label={gettext("Open in Spotify")}
          >
            <.provider_icon provider={:spotify} class="w-6 h-6" />
          </a>
        </div>

        <form
          :if={@state != :done}
          id="pick-plan"
          phx-submit="plan"
          phx-target={@myself}
          class="board-line mt-5 pt-4 flex flex-wrap items-end gap-3"
        >
          <div class="flex-1 min-w-40">
            <.input
              id="pick-plan-date"
              type="date"
              name="date"
              value={@pick.planned_on}
              min={@today}
              required
              label={gettext("Planned on")}
            />
          </div>
          <.button type="submit" variant="outline" class="mb-3">
            {if @pick.planned_on, do: gettext("Move"), else: gettext("Plan")}
          </.button>
          <.button
            :if={@pick.planned_on}
            type="button"
            variant="outline"
            class="mb-3"
            phx-click="unplan"
            phx-target={@myself}
            title={gettext("Back to backlog")}
          >
            {gettext("Cancel")}
          </.button>
        </form>

        <div :if={@matching} class="board-line mt-5 pt-4">
          <.live_component module={EntryMatchComponent} id={"match-#{@pick.id}"} pick={@pick} />
        </div>

        <:footer>
          <.button
            :if={@state != :done}
            type="button"
            variant="ghost"
            class="mr-auto"
            phx-click="remove"
            phx-target={@myself}
            data-confirm={gettext("Remove this album from your backlog?")}
          >
            {gettext("Remove")}
          </.button>
          <.button :if={@state in [:coming, :no_date]} patch={@edit} variant="outline">{gettext("Edit")}</.button>
          <.button
            :if={@state in [:coming, :no_date] && !@matching}
            type="button"
            variant="outline"
            phx-click="match"
            phx-target={@myself}
          >
            {gettext("Find on Spotify")}
          </.button>
          <.button :if={@state == :done} navigate={~p"/sessions/#{@username}/#{@pick.session.share_token}"} variant="primary">
            {gettext("Results")}
          </.button>
          <.button :if={@state != :done} navigate={start_path(@pick)} variant="primary">{gettext("Start a session")}</.button>
        </:footer>
      </.modal>
    </div>
    """
  end

  @impl true
  def handle_event("match", _params, socket), do: {:noreply, assign(socket, :matching, true)}

  def handle_event("plan", %{"date" => date}, socket) do
    case Date.from_iso8601(date) do
      {:ok, date} -> {:noreply, plan(socket, date)}
      {:error, _reason} -> {:noreply, socket}
    end
  end

  def handle_event("unplan", _params, socket), do: {:noreply, plan(socket, nil)}

  def handle_event("remove", _params, %{assigns: %{pick: pick}} = socket) do
    Backlog.remove_entry(pick.user_id, pick.id)
    {:noreply, socket |> put_flash(:info, gettext("Album removed")) |> push_patch(to: socket.assigns.back)}
  end

  defp plan(%{assigns: %{pick: pick}} = socket, date) do
    Backlog.plan_entry(pick.user_id, pick.id, date)
    push_patch(socket, to: socket.assigns.back)
  end
end
