defmodule PremiereEcouteWeb.Awards.BallotLive do
  @moduledoc """
  Viewer page of a streamer's album of the year vote.

  The viewer picks nominees in order to build their top, reorders it and submits it. A ballot can be replaced while the vote is open. Once the vote is revealed, the page shows the results.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Awards.Components

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Awards

  @impl true
  def mount(%{"username" => username, "year" => year}, _session, socket) do
    viewer = socket.assigns.current_scope.user

    with %Accounts.User{} = streamer <- Accounts.get_user_by_username(username),
         {year, ""} <- Integer.parse(year),
         %{status: status} = award when status != :draft <- Awards.get_award(streamer, year) do
      ballot = Awards.get_ballot(award, viewer)

      socket
      |> assign(:streamer, streamer)
      |> assign(:award, award)
      |> assign(:picks, if(ballot, do: ballot.picks, else: []))
      |> assign(:saved?, not is_nil(ballot))
      |> assign(:results, if(Awards.revealed?(award), do: Awards.results(award)))
      |> then(fn socket -> {:ok, socket} end)
    else
      _ ->
        socket
        |> put_flash(:error, gettext("This vote is not available"))
        |> redirect(to: ~p"/")
        |> then(fn socket -> {:ok, socket} end)
    end
  end

  @impl true
  def handle_event("toggle", %{"id" => id}, %{assigns: %{picks: picks, award: award}} = socket) do
    id = String.to_integer(id)

    picks =
      cond do
        id in picks -> List.delete(picks, id)
        length(picks) < award.top_n -> picks ++ [id]
        true -> picks
      end

    {:noreply, assign(socket, picks: picks, saved?: false)}
  end

  def handle_event("move", %{"index" => index, "by" => by}, %{assigns: %{picks: picks}} = socket) do
    from = String.to_integer(index)
    to = from + String.to_integer(by)

    if to in 0..(length(picks) - 1)//1 do
      {pick, rest} = List.pop_at(picks, from)
      {:noreply, assign(socket, picks: List.insert_at(rest, to, pick), saved?: false)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("submit", _params, socket) do
    case Awards.cast_ballot(socket.assigns.award, socket.assigns.current_scope.user, socket.assigns.picks) do
      {:ok, _ballot} ->
        socket
        |> assign(:saved?, true)
        |> put_flash(:info, gettext("Your top is saved. You can change it until the vote closes."))
        |> then(fn socket -> {:noreply, socket} end)

      {:error, :closed} ->
        {:noreply, put_flash(socket, :error, gettext("The vote is closed"))}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, gettext("Your top could not be saved. Please try again."))}
    end
  end

  defp nominee(%{nominees: nominees}, id), do: Enum.find(nominees, &(&1.id == id))
end
