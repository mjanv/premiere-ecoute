defmodule PremiereEcouteWeb.Accounts.TermsAcceptanceLive do
  @moduledoc """
  Terms acceptance LiveView.

  Asks new users to accept the terms of use during the Twitch authentication flow, and informs them of the privacy and cookies policies.
  """

  use PremiereEcouteWeb, :live_view

  @doc """
  Initializes the terms acceptance page, or redirects home without a pending authentication session.
  """
  @impl true
  def mount(_params, session, socket) do
    if pending_auth = session["pending_twitch_auth"] do
      {:ok, assign(socket, pending_auth: pending_auth)}
    else
      socket
      |> put_flash(:error, "Authentication session expired")
      |> redirect(to: ~p"/")
      |> then(fn socket -> {:ok, socket} end)
    end
  end

  @doc """
  Handles user consent events for legal document acceptance.

  Redirects to registration completion once the terms are accepted, shows an error if they are not, or handles registration decline.
  """
  @impl true
  def handle_event("accept_terms", %{"consent" => %{"terms" => "true"}}, socket) do
    socket
    |> redirect(to: ~p"/auth/twitch/complete?terms=true")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("accept_terms", _params, socket) do
    socket
    |> put_flash(:error, "You must accept all required terms to continue")
    |> then(fn socket -> {:noreply, socket} end)
  end

  def handle_event("decline_terms", _params, socket) do
    socket
    |> put_flash(:info, "Registration declined")
    |> redirect(to: ~p"/")
    |> then(fn socket -> {:noreply, socket} end)
  end
end
