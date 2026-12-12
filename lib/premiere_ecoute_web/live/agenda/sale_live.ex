defmodule PremiereEcouteWeb.Agenda.SaleLive do
  @moduledoc """
  A sale in full: its phases in order with their buy links, its shows, who added it, and the bookmark button.
  Its creator also cancels, deletes, restores it and reverts its latest change from the history.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Agenda.Components

  alias PremiereEcoute.Agenda
  alias PremiereEcoute.Events.SaleCreated
  alias PremiereEcoute.Events.SaleDeleted
  alias PremiereEcoute.Events.SaleReverted
  alias PremiereEcoute.Events.SaleUpdated
  alias PremiereEcouteCore.FeatureFlag

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    viewer = current_user(socket)

    if FeatureFlag.disabled?(:agenda, for: viewer) do
      {:ok, push_navigate(socket, to: ~p"/home")}
    else
      with {id, ""} <- Integer.parse(id),
           %{} = sale <- Agenda.get_sale(id, viewer) do
        {:ok,
         socket
         |> assign(:zone, browser_timezone(socket))
         |> assign(:now, DateTime.utc_now())
         |> assign_sale(sale)}
      else
        _ ->
          {:ok, socket |> put_flash(:error, gettext("This sale does not exist.")) |> push_navigate(to: ~p"/agenda")}
      end
    end
  end

  @impl true
  def handle_event("bookmark", _params, socket) do
    %{sale: sale, bookmarked: bookmarked} = socket.assigns
    user = current_user(socket)

    if bookmarked, do: Agenda.unbookmark(user, sale), else: Agenda.bookmark(user, sale)

    {:noreply, assign(socket, :bookmarked, not bookmarked)}
  end

  def handle_event("cancel_sale", _params, socket), do: act(socket, &Agenda.cancel_sale/2, gettext("Sale cancelled."))
  def handle_event("delete_sale", _params, socket), do: act(socket, &Agenda.delete_sale/2, gettext("Sale deleted."))
  def handle_event("revert", _params, socket), do: act(socket, &Agenda.revert_sale/2, gettext("Latest change reverted."))

  defp act(socket, action, message) do
    user = current_user(socket)

    case action.(user, socket.assigns.sale) do
      {:ok, sale} ->
        {:noreply, socket |> assign_sale(Agenda.get_sale(sale.id, user)) |> put_flash(:info, message)}

      {:error, :nothing_to_revert} ->
        {:noreply, put_flash(socket, :error, gettext("Nothing left to revert."))}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, gettext("This change could not be saved."))}
    end
  end

  defp assign_sale(socket, sale) do
    user = current_user(socket)
    creator? = user != nil and user.id == sale.user_id

    socket
    |> assign(:sale, sale)
    |> assign(:creator?, creator?)
    |> assign(:bookmarked, Agenda.bookmarked?(user, sale))
    |> assign(:state, Agenda.sale_state(sale, socket.assigns.now))
    |> assign(:phases, Agenda.ordered_phases(sale))
    |> assign(:shows, Enum.sort_by(sale.shows, & &1.date, Date))
    |> assign(:history, if(creator?, do: sale |> Agenda.history() |> Enum.reverse(), else: []))
    |> assign(:page_title, Enum.map_join(sale.artists, " · ", & &1.name))
  end

  defp current_user(socket) do
    case socket.assigns[:current_scope] do
      %{user: user} -> user
      _ -> nil
    end
  end

  defp state_badge(:open), do: {"success", gettext("On sale")}
  defp state_badge(:upcoming), do: {"info", gettext("Upcoming")}
  defp state_badge(:announced), do: {"secondary", gettext("Announced")}
  defp state_badge(:closed), do: {"stopped", gettext("Over")}
  defp state_badge(:cancelled), do: {"cancelled", gettext("Cancelled")}

  defp event_label(%SaleCreated{}), do: gettext("Created")
  defp event_label(%SaleUpdated{}), do: gettext("Edited")
  defp event_label(%SaleDeleted{}), do: gettext("Deleted")
  defp event_label(%SaleReverted{}), do: gettext("Reverted")

  defp event_detail(%SaleUpdated{changes: changes}), do: changes |> Map.keys() |> Enum.map_join(", ", &field_label/1)
  defp event_detail(_), do: nil

  defp field_label(:timezone), do: gettext("timezone")
  defp field_label(:artists), do: gettext("artists")
  defp field_label(:shows), do: gettext("shows")
  defp field_label(:phases), do: gettext("phases")
end
