defmodule PremiereEcouteWeb.Agenda.SaleFormLive do
  @moduledoc """
  Adds a sale, or lets its creator edit it. Four blocks: artists (picked from the discography or typed), shows,
  the zone the sale was announced in, and its phases, whose times are typed as wall-clock times in that zone.

  The raw form params are the state: rows are added and removed on them, and every change rebuilds the changeset.
  """

  use PremiereEcouteWeb, :live_view

  on_mount {PremiereEcouteWeb.UserAuth, :require_authenticated}

  import PremiereEcouteWeb.Agenda.Components

  alias Phoenix.HTML.Form
  alias PremiereEcoute.Agenda
  alias PremiereEcoute.Agenda.Sale
  alias PremiereEcoute.Agenda.Sale.Phase
  alias PremiereEcoute.Discography
  alias PremiereEcouteCore.FeatureFlag
  alias PremiereEcouteCore.Timezone

  # New rows carry only real defaults: a blank key would count as a used input and show "can't be blank" at once.
  @rows %{"artists" => %{}, "shows" => %{}, "phases" => %{"kind" => "general"}}

  @impl true
  def mount(params, _session, socket) do
    user = socket.assigns.current_scope.user

    if FeatureFlag.disabled?(:agenda, for: user) do
      {:ok, push_navigate(socket, to: ~p"/home")}
    else
      case socket.assigns.live_action do
        :new ->
          zone = browser_timezone(socket) || "Europe/Paris"
          params = %{"timezone" => zone, "artists" => %{"0" => @rows["artists"]}, "phases" => %{"0" => @rows["phases"]}}
          {:ok, socket |> assign(:sale, %Sale{}) |> assign(:page_title, gettext("Add a sale")) |> start(params)}

        :edit ->
          with {id, ""} <- Integer.parse(params["id"]),
               %Sale{user_id: user_id, deleted_at: nil} = sale when user_id == user.id <- Agenda.get_sale(id, user) do
            {:ok, socket |> assign(:sale, sale) |> assign(:page_title, gettext("Edit sale")) |> start(to_params(sale))}
          else
            _ -> {:ok, push_navigate(socket, to: ~p"/agenda/#{params["id"]}")}
          end
      end
    end
  end

  defp start(socket, params) do
    socket
    |> assign(:timezones, Timezone.list())
    |> assign(:suggestions, %{})
    |> assign_form(params, nil)
  end

  @impl true
  def handle_event("validate", %{"sale" => params}, socket) do
    previous = socket.assigns.params["artists"] || %{}
    artists = params["artists"] || %{}

    # A renamed artist is free text again until a suggestion is picked.
    artists =
      Map.new(artists, fn {i, artist} ->
        if artist["name"] != get_in(previous, [i, "name"]), do: {i, Map.delete(artist, "artist_id")}, else: {i, artist}
      end)

    suggestions =
      Enum.reduce(artists, socket.assigns.suggestions, fn {i, artist}, acc ->
        name = artist["name"] || ""

        cond do
          name == get_in(previous, [i, "name"]) -> acc
          String.length(String.trim(name)) < 2 -> Map.delete(acc, i)
          true -> Map.put(acc, i, name |> String.trim() |> Discography.search_artists() |> Enum.take(5))
        end
      end)

    {:noreply,
     socket
     |> assign(:suggestions, suggestions)
     |> assign_form(Map.put(params, "artists", artists), :validate)}
  end

  def handle_event("pick_artist", %{"index" => i, "id" => id, "name" => name}, socket) do
    params = put_in(socket.assigns.params, ["artists", i], %{"name" => name, "artist_id" => id})

    {:noreply, socket |> update(:suggestions, &Map.delete(&1, i)) |> assign_form(params, socket.assigns.form.source.action)}
  end

  def handle_event("add", %{"list" => list}, socket) when is_map_key(@rows, list) do
    rows = socket.assigns.params[list] || %{}
    params = Map.put(socket.assigns.params, list, Map.put(rows, to_string(map_size(rows)), @rows[list]))

    {:noreply, assign_form(socket, params, socket.assigns.form.source.action)}
  end

  def handle_event("remove", %{"list" => list, "index" => index}, socket) when is_map_key(@rows, list) do
    rows =
      (socket.assigns.params[list] || %{})
      |> Enum.sort_by(fn {i, _} -> String.to_integer(i) end)
      |> Enum.reject(fn {i, _} -> i == index end)
      |> Enum.with_index(fn {_, row}, i -> {to_string(i), row} end)
      |> Map.new()

    {:noreply, socket |> assign(:suggestions, %{}) |> assign_form(Map.put(socket.assigns.params, list, rows), :validate)}
  end

  def handle_event("save", %{"sale" => params}, socket) do
    user = socket.assigns.current_scope.user

    result =
      case socket.assigns.live_action do
        :new -> Agenda.create_sale(user, params)
        :edit -> Agenda.update_sale(user, socket.assigns.sale, params)
      end

    case result do
      {:ok, sale} ->
        {:noreply, socket |> put_flash(:info, gettext("Sale saved.")) |> push_navigate(to: ~p"/agenda/#{sale.id}")}

      {:error, %Ecto.Changeset{}} ->
        {:noreply, assign_form(socket, params, :insert)}

      {:error, :forbidden} ->
        {:noreply, socket |> put_flash(:error, gettext("Only its creator edits a sale.")) |> push_navigate(to: ~p"/agenda")}
    end
  end

  defp assign_form(socket, params, action) do
    changeset = socket.assigns.sale |> Sale.changeset(params) |> Map.put(:action, action)

    socket
    |> assign(:params, params)
    |> assign(:form, to_form(changeset, as: :sale))
  end

  # A sale as form params, phase times as wall-clock times in its zone.
  defp to_params(sale) do
    local = fn
      nil -> ""
      at -> at |> DateTime.shift_zone!(sale.timezone, Tzdata.TimeZoneDatabase) |> Calendar.strftime("%Y-%m-%dT%H:%M")
    end

    indexed = fn rows, f -> rows |> Enum.with_index(fn row, i -> {to_string(i), f.(row)} end) |> Map.new() end

    %{
      "timezone" => sale.timezone,
      "artists" => indexed.(sale.artists, &%{"name" => &1.name, "artist_id" => &1.artist_id && to_string(&1.artist_id)}),
      "shows" =>
        indexed.(sale.shows, fn show ->
          %{
            "date" => show.date && Date.to_iso8601(show.date),
            "time" => show.time && Calendar.strftime(show.time, "%H:%M"),
            "venue" => show.venue,
            "city" => show.city,
            "country" => show.country
          }
        end),
      "phases" =>
        indexed.(sale.phases, fn phase ->
          %{
            "kind" => Atom.to_string(phase.kind),
            "label" => phase.label,
            "status" => if(phase.status == :cancelled, do: "cancelled"),
            "opens_at_local" => local.(phase.opens_at),
            "closes_at_local" => local.(phase.closes_at),
            "url" => phase.url,
            "notes" => phase.notes
          }
        end)
    }
  end

  defp platform_preview(form) do
    case Form.input_value(form, :url) do
      "http" <> _ = url -> if URI.parse(url).host, do: Phase.platform(url)
      _ -> nil
    end
  end
end
