defmodule PremiereEcouteWeb.Agenda.SignInController do
  @moduledoc """
  Sends a visitor back to a sale once logged in. The route sits behind `require_authenticated_user`, which stores
  it as the return path, so an anonymous visitor who wants to bookmark lands back on the sale after login.
  """

  use PremiereEcouteWeb, :controller

  @doc "Redirects to the sale."
  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, %{"id" => id}), do: redirect(conn, to: ~p"/agenda/#{id}")
end
