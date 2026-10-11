defmodule PremiereEcouteWeb.Twitch.HistoryAccess do
  @moduledoc """
  LiveView on_mount hook guarding `/twitch/history/:id` pages.

  Rejects ids that are not server-generated UUIDs and ids that do not belong to the current user (files are stored per user), before any LiveView builds a filesystem path.
  """

  use PremiereEcouteWeb, :verified_routes

  alias PremiereEcoute.Twitch.History

  @doc "Halts with a redirect when the `id` param is not a stored history of the current user."
  @spec on_mount(atom(), map(), map(), Phoenix.LiveView.Socket.t()) :: {:cont | :halt, Phoenix.LiveView.Socket.t()}
  def on_mount(:authorize, %{"id" => id}, _session, socket) do
    case socket.assigns do
      %{current_scope: %{user: %{id: user_id}}} when is_integer(user_id) ->
        if History.exists?(user_id, id), do: {:cont, socket}, else: {:halt, deny(socket)}

      _ ->
        {:halt, deny(socket)}
    end
  end

  def on_mount(:authorize, _params, _session, socket), do: {:cont, socket}

  defp deny(socket) do
    socket
    |> Phoenix.LiveView.put_flash(:error, "Twitch history not found")
    |> Phoenix.LiveView.redirect(to: ~p"/twitch/history")
  end
end
