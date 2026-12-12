defmodule PremiereEcouteWeb.Agenda.OverlayLive do
  @moduledoc """
  OBS overlay of the agenda: every sale phase of the current month that is still upcoming or open, as a list of
  tickets on a transparent background. It shows all sales, whoever bookmarked them, and scrolls when they do not
  fit. Refreshed every minute, so new sales appear and closed ones drop off.

  Gated by the `:agenda` flag for the streamer whose URL it is: while it is off, the overlay stays empty.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Agenda.Components

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Agenda
  alias PremiereEcouteCore.FeatureFlag

  @fallback_zone "Europe/Paris"
  @refresh :timer.minutes(1)

  @impl true
  def mount(%{"username" => username}, _session, socket) do
    case User.get_user_by_username(username) do
      nil ->
        {:ok, redirect(socket, to: "/")}

      user ->
        enabled = FeatureFlag.enabled?(:agenda, for: user)
        if connected?(socket) and enabled, do: :timer.send_interval(@refresh, :refresh)

        {:ok,
         socket
         |> assign(:enabled, enabled)
         |> assign(:zone, browser_timezone(socket) || @fallback_zone)
         |> load()}
    end
  end

  @impl true
  def handle_info(:refresh, socket), do: {:noreply, load(socket)}
  def handle_info(_message, socket), do: {:noreply, socket}

  defp load(%{assigns: %{enabled: false}} = socket), do: socket |> assign(:now, DateTime.utc_now()) |> assign(:tickets, [])

  defp load(%{assigns: %{zone: zone}} = socket) do
    now = DateTime.utc_now()
    month = now |> DateTime.shift_zone!(zone, Tzdata.TimeZoneDatabase) |> DateTime.to_date() |> Date.beginning_of_month()
    next_month = month |> Date.end_of_month() |> Date.add(1)

    socket
    |> assign(:now, now)
    |> assign(:tickets, Agenda.live_openings(midnight(month, zone), midnight(next_month, zone), now))
  end
end
