defmodule PremiereEcouteWeb.Awards.ManageLive do
  @moduledoc """
  Streamer page of the album of the year vote.

  Creates the vote of a year, curates its nominees (albums of the year's sessions and albums found outside of them), opens it to viewers, follows the ballots live and closes it.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Awards.Components

  alias Phoenix.LiveView.AsyncResult
  alias PremiereEcoute.Awards

  @impl true
  def mount(params, _session, socket) do
    year = parse_year(params["year"])

    socket
    |> assign(:year, year)
    |> assign(:search_form, to_form(%{"query" => ""}))
    |> assign(:search_albums, AsyncResult.ok([]))
    |> assign_award(Awards.get_award(socket.assigns.current_scope.user, year))
    |> then(fn socket -> {:ok, socket} end)
  end

  @impl true
  def handle_event("create", _params, socket) do
    socket.assigns.current_scope.user
    |> Awards.create_award(socket.assigns.year)
    |> reply(socket)
  end

  def handle_event("import_sessions", _params, socket) do
    socket.assigns.award |> Awards.nominate_from_sessions() |> reply(socket)
  end

  def handle_event("remove_nominee", %{"id" => id}, socket) do
    socket.assigns.award |> Awards.remove_nominee(String.to_integer(id)) |> reply(socket)
  end

  def handle_event("update_settings", %{"award" => attrs}, socket) do
    socket.assigns.award |> Awards.update_award(Map.take(attrs, ["title", "top_n"])) |> reply(socket)
  end

  def handle_event("open", _params, socket) do
    socket.assigns.award |> Awards.open_award() |> reply(socket)
  end

  def handle_event("close", _params, socket) do
    socket.assigns.award |> Awards.close_award() |> reply(socket)
  end

  def handle_event("search_albums", %{"query" => query}, socket) when byte_size(query) > 2 do
    socket
    |> assign(:search_albums, AsyncResult.loading())
    |> start_async(:search, fn -> PremiereEcoute.Apis.spotify().search_albums(query) end)
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("search_albums", _params, socket), do: {:noreply, assign(socket, :search_albums, AsyncResult.ok([]))}

  def handle_event("add_album", %{"album_id" => album_id}, socket) do
    with %{result: albums} when is_list(albums) <- socket.assigns.search_albums,
         %{} = album <- Enum.find(albums, &(Map.get(&1.provider_ids, :spotify) == album_id)) do
      socket = assign(socket, :search_albums, AsyncResult.ok([]))
      socket.assigns.award |> Awards.nominate_outside(album) |> reply(socket)
    else
      _ -> {:noreply, socket}
    end
  end

  @impl true
  def handle_async(:search, {:ok, {:ok, albums}}, socket), do: {:noreply, assign(socket, :search_albums, AsyncResult.ok(albums))}

  def handle_async(:search, _result, socket) do
    socket
    |> assign(:search_albums, AsyncResult.ok([]))
    |> put_flash(:error, gettext("Search failed. Please try again."))
    |> then(fn socket -> {:noreply, socket} end)
  end

  @impl true
  def handle_info({:ballot_cast, _award_id}, socket) do
    {:noreply, assign(socket, :results, Awards.results(socket.assigns.award))}
  end

  defp reply({:ok, award}, socket), do: {:noreply, assign_award(socket, award)}

  defp reply({:error, :not_enough_nominees}, socket),
    do: flash(socket, gettext("Add at least as many nominees as the size of the top."))

  defp reply({:error, :already_nominated}, socket), do: flash(socket, gettext("This album is already nominated"))
  defp reply({:error, :invalid_status}, socket), do: flash(socket, gettext("Nominees cannot change once the vote is open"))
  defp reply({:error, _reason}, socket), do: flash(socket, gettext("Something went wrong. Please try again."))

  defp flash(socket, message), do: {:noreply, put_flash(socket, :error, message)}

  defp assign_award(socket, nil) do
    socket
    |> assign(:award, nil)
    |> assign(:results, nil)
    |> assign(:settings_form, nil)
  end

  defp assign_award(socket, award) do
    socket
    |> subscribe(award)
    |> assign(:award, award)
    |> assign(:results, if(award.status == :draft, do: nil, else: Awards.results(award)))
    |> assign(:settings_form, to_form(Awards.change_award(award)))
    |> assign(:ballot_url, url(~p"/awards/#{socket.assigns.current_scope.user.username}/#{award.year}"))
  end

  defp badge_status(:draft), do: "preparing"
  defp badge_status(:open), do: "active"
  defp badge_status(:closed), do: "completed"

  defp status_label(:draft), do: gettext("Draft")
  defp status_label(:open), do: gettext("Open")
  defp status_label(:closed), do: gettext("Closed")

  # Subscribes once to the ballots of the award, as soon as it is connected.
  defp subscribe(socket, award) do
    if connected?(socket) and not Map.get(socket.assigns, :subscribed, false) do
      PremiereEcoute.PubSub.subscribe(Awards.topic(award))
      assign(socket, :subscribed, true)
    else
      socket
    end
  end

  defp parse_year(nil), do: Date.utc_today().year

  defp parse_year(year) do
    case Integer.parse(year) do
      {year, ""} -> year
      _ -> Date.utc_today().year
    end
  end
end
