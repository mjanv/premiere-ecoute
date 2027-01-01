defmodule PremiereEcouteWeb.Sessions.Components.EntryFormComponent do
  @moduledoc """
  Modal to add an album to the backlog, from Spotify or not released yet, or to change an entry that is not on Spotify yet.

  With a `date`, what is added is planned on that day. It goes back to `back` once done.
  """

  use PremiereEcouteWeb, :live_component

  import PremiereEcouteWeb.Sessions.Components.BacklogComponents

  alias Phoenix.LiveView.AsyncResult
  alias PremiereEcoute.Apis
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.Backlog.Entry
  alias PremiereEcoute.Sessions.Backlog.Services.AlbumMatch

  @impl true
  def mount(socket) do
    {:ok,
     assign(socket,
       albums: AsyncResult.ok([]),
       artists: [],
       same_artist: [],
       waiting: false,
       entry: nil,
       form: nil
     )}
  end

  @impl true
  def update(assigns, socket) do
    socket = assign(socket, assigns)

    if socket.assigns.form do
      {:ok, socket}
    else
      pick = socket.assigns.pick
      # An entry to change is in the form; one to add is searched first
      {:ok, socket |> assign(waiting: pick != nil) |> put_values(values(pick || %Entry{release_precision: :unknown}))}
    end
  end

  defp values(%Entry{release_date: date} = pick) do
    from = date || Date.utc_today()

    %{
      "artist" => pick.artist || "",
      "artist_id" => pick.artist_id,
      "cover_url" => pick.cover_url,
      "name" => pick.name || "",
      "precision" => to_string(pick.release_precision),
      "day" => if(date, do: Date.to_iso8601(date), else: ""),
      "month" => from.month |> to_string() |> String.pad_leading(2, "0"),
      "quarter" => to_string(Date.quarter_of_year(from)),
      "year" => to_string(from.year),
      "estimated" => to_string(pick.release_estimated)
    }
  end

  defp put_values(socket, values, errors \\ []),
    do: assign(socket, values: values, form: to_form(values, as: "pick", errors: errors))

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.modal id="pick-form" show on_cancel={JS.patch(@back)} size="lg">
        <:header>{title(@pick, @date)}</:header>

        <div :if={!@pick} class="mb-4">
          <form id="pick-search" phx-change="search" phx-submit="search" phx-target={@myself} class="board-bar mb-0">
            <label class="board-search">
              <.icon name="hero-magnifying-glass" class="w-5 h-5" />
              <input
                type="text"
                name="query"
                placeholder={gettext("Search Spotify albums...")}
                aria-label={gettext("Search Spotify albums...")}
                autocomplete="off"
                phx-debounce="300"
                phx-mounted={JS.focus()}
              />
            </label>
          </form>
          <div :if={@albums.loading} class="flex items-center gap-3 p-4">
            <.loading_spinner size="sm" />{gettext("Searching albums...")}
          </div>
          <p :if={@albums.failed} role="alert" class="board-label board-label-error p-4">
            {gettext("Search failed. Please try again.")}
          </p>
          <div :if={@albums.ok? && @albums.result != []} class="max-h-80 overflow-y-auto">
            <.album_choice
              :for={album <- @albums.result}
              title={album.name}
              subtitle={album.artist}
              cover={album.cover_url}
              fact={album.release_date && to_string(album.release_date.year)}
              phx-click="add"
              phx-value-album_id={album.album_id}
              phx-target={@myself}
            />
          </div>
        </div>

        <button
          :if={!@pick}
          type="button"
          class="board-option w-full"
          aria-pressed={to_string(@waiting)}
          phx-click="toggle_waiting"
          phx-target={@myself}
        >
          <b>{gettext("Not released yet?")}</b>
        </button>

        <.form :if={@waiting} for={@form} id="pick-entry" phx-change="change" phx-submit="save" phx-target={@myself} class="pt-4">
          <div class="relative">
            <.input field={@form[:artist]} label={gettext("Artist")} autocomplete="off" phx-debounce="300" maxlength="255" />
            <div :if={@artists != []} id="pick-artists" class="board-drop">
              <.album_choice
                :for={artist <- @artists}
                title={artist.name}
                cover={Artist.image_url(artist, 320)}
                phx-click="choose_artist"
                phx-value-id={artist.provider_ids[:spotify]}
                phx-target={@myself}
              />
            </div>
          </div>
          <p :if={@same_artist != []} id="pick-same-artist" class="board-label board-label-info whitespace-normal pb-3">
            {gettext("Already in your backlog: %{albums}", albums: Enum.map_join(@same_artist, ", ", &known/1))}
          </p>
          <.input
            field={@form[:name]}
            label={gettext("Title")}
            placeholder={gettext("Leave it empty if it is not known")}
            autocomplete="off"
            maxlength="500"
          />
          <div class="grid sm:grid-cols-3 gap-x-4">
            <.input field={@form[:precision]} type="select" label={gettext("Release")} options={precisions()} />
            <.input :if={@values["precision"] == "day"} field={@form[:day]} type="date" label={gettext("Day")} />
            <.input
              :if={@values["precision"] == "month"}
              field={@form[:month]}
              type="select"
              label={gettext("Month")}
              options={months()}
            />
            <.input
              :if={@values["precision"] == "quarter"}
              field={@form[:quarter]}
              type="select"
              label={gettext("Quarter")}
              options={for q <- 1..4, do: {gettext("Q%{quarter}", quarter: q), to_string(q)}}
            />
            <.input
              :if={@values["precision"] in ~w(month quarter year)}
              field={@form[:year]}
              type="number"
              label={gettext("Year")}
              min="1900"
              max="9998"
            />
            <div :if={@values["precision"] == "day"} class="flex items-center gap-3 sm:pt-5">
              <input type="hidden" name="pick[estimated]" value="false" />
              <.board_switch
                name="pick[estimated]"
                value="true"
                checked={@values["estimated"] == "true"}
                label={gettext("Estimated")}
              />
              <span>{gettext("Estimated")}</span>
            </div>
          </div>
          <p :for={error <- release_errors(@form)} role="alert" class="board-label board-label-error pb-3">{error}</p>
          <div class="board-buttons">
            <.button type="button" variant="ghost" phx-click={JS.patch(@back)}>{gettext("Cancel")}</.button>
            <.button type="submit" variant="primary">{if @pick, do: gettext("Save"), else: gettext("Add")}</.button>
          </div>
        </.form>
      </.modal>
    </div>
    """
  end

  defp title(%Entry{}, _date), do: gettext("Edit the album")
  defp title(nil, nil), do: gettext("Add an album")
  defp title(nil, date), do: gettext("Add an album on %{date}", date: Dates.strftime(date, "%B %d, %Y"))

  defp known(pick), do: "#{pick.name || gettext("Album to come")} (#{release_label(pick)})"

  defp precisions do
    [
      {gettext("Unknown"), "unknown"},
      {gettext("Day"), "day"},
      {gettext("Month"), "month"},
      {gettext("Quarter"), "quarter"},
      {gettext("Year"), "year"}
    ]
  end

  defp months do
    for month <- 1..12, do: {Dates.strftime(Date.new!(2027, month, 1), "%B"), month |> to_string() |> String.pad_leading(2, "0")}
  end

  defp release_errors(form), do: for({:release, _error} <- form.errors, do: gettext("This date is not valid."))

  @impl true
  def handle_event("search", %{"query" => query}, socket) when byte_size(query) > 2 do
    {:noreply,
     socket
     |> assign(:albums, AsyncResult.loading())
     |> start_async(:search, fn -> Apis.spotify().search_albums(query) end)}
  end

  def handle_event("search", _params, socket), do: {:noreply, assign(socket, :albums, AsyncResult.ok([]))}

  def handle_event("add", %{"album_id" => id}, socket) do
    case Enum.find(socket.assigns.albums.result || [], &(&1.album_id == id)) do
      nil -> {:noreply, socket}
      album -> {:noreply, add(socket, Map.take(album, [:album_id, :name, :artist, :cover_url, :release_date]))}
    end
  end

  def handle_event("toggle_waiting", _params, socket), do: {:noreply, update(socket, :waiting, &(!&1))}

  def handle_event("change", %{"pick" => params} = event, socket) do
    socket = put_values(socket, merge(socket.assigns.values, params))

    if event["_target"] == ["pick", "artist"],
      do: {:noreply, socket |> assign_same_artist() |> search_artists(params["artist"])},
      else: {:noreply, socket}
  end

  def handle_event("choose_artist", %{"id" => id}, socket) do
    case Enum.find(socket.assigns.artists, &(&1.provider_ids[:spotify] == id)) do
      nil ->
        {:noreply, socket}

      artist ->
        chosen = %{"artist" => artist.name, "artist_id" => id, "cover_url" => Artist.image_url(artist, 320)}
        {:noreply, socket |> assign(:artists, []) |> put_values(Map.merge(socket.assigns.values, chosen)) |> assign_same_artist()}
    end
  end

  def handle_event("save", %{"pick" => params}, socket) do
    values = merge(socket.assigns.values, params)
    socket = put_values(socket, values)

    attrs = %{
      artist: String.trim(values["artist"]),
      artist_id: values["artist_id"],
      name: presence(values["name"]),
      cover_url: values["cover_url"]
    }

    attrs = Map.merge(attrs, release(values))
    {:noreply, if(socket.assigns.pick, do: save(socket, socket.assigns.pick, attrs), else: add(socket, attrs))}
  end

  # Two albums of an artist may be expected: it is only said
  defp assign_same_artist(%{assigns: %{pick: nil, user_id: user_id, values: values}} = socket),
    do: assign(socket, :same_artist, Backlog.waiting_for_artist(user_id, values["artist"]))

  defp assign_same_artist(socket), do: socket

  # An artist typed by hand is no longer the one chosen on Spotify, nor is their picture
  defp merge(%{"artist" => artist} = values, %{"artist" => typed} = params) when artist != typed,
    do: values |> Map.merge(params) |> Map.merge(%{"artist_id" => nil, "cover_url" => nil})

  defp merge(values, params), do: Map.merge(values, params)

  defp presence(text), do: if(String.trim(text) == "", do: nil, else: String.trim(text))

  defp release(values) do
    year = values["year"]

    text =
      case values["precision"] do
        "day" -> if values["day"] == "", do: "?", else: values["day"]
        "month" -> "#{year}-#{values["month"]}"
        "quarter" -> "#{year}-Q#{values["quarter"]}"
        "year" -> if year == "", do: "?", else: year
        _ -> nil
      end

    %{release: text, release_estimated: values["estimated"] == "true"}
  end

  defp search_artists(socket, name) when byte_size(name) > 2 do
    start_async(socket, :artists, fn -> Apis.spotify().search_artists(name) end)
  end

  defp search_artists(socket, _name), do: assign(socket, :artists, [])

  defp add(%{assigns: %{user_id: user_id, date: date}} = socket, attrs) do
    with {:ok, pick} <- Backlog.add_entry(user_id, attrs),
         {:ok, _pick} <- if(date, do: Backlog.plan_entry(user_id, pick.id, date), else: {:ok, pick}) do
      socket |> put_flash(:info, gettext("Album added")) |> push_patch(to: socket.assigns.back)
    else
      {:error, %Ecto.Changeset{} = changeset} -> put_values(socket, socket.assigns.values, changeset.errors)
      {:error, _reason} -> put_flash(socket, :error, gettext("Could not add album"))
    end
  end

  defp save(%{assigns: %{user_id: user_id}} = socket, pick, attrs) do
    case Backlog.update_entry(user_id, pick.id, attrs) do
      {:ok, _pick} -> push_patch(socket, to: socket.assigns.back)
      {:error, %Ecto.Changeset{} = changeset} -> put_values(socket, socket.assigns.values, changeset.errors)
      {:error, :not_found} -> push_patch(socket, to: socket.assigns.back)
    end
  end

  @impl true
  def handle_async(:search, {:ok, {:ok, albums}}, socket) do
    {:noreply, assign(socket, :albums, albums |> Enum.map(&AlbumMatch.to_entry/1) |> AsyncResult.ok())}
  end

  def handle_async(:search, failure, socket) do
    {:noreply, assign(socket, :albums, AsyncResult.failed(AsyncResult.ok([]), failure))}
  end

  # Without them, the name is typed by hand
  def handle_async(:artists, {:ok, {:ok, artists}}, socket), do: {:noreply, assign(socket, :artists, artists)}
  def handle_async(:artists, _failure, socket), do: {:noreply, assign(socket, :artists, [])}
end
