defmodule PremiereEcouteWeb.Sessions.BacklogRedirectController do
  @moduledoc """
  Leads the address of the viewer submissions that streamers shared before, `/sessions/:username/pick`, to the current one.
  """

  use PremiereEcouteWeb, :controller

  @doc "Redirects to the page where viewers add albums to the backlog of a streamer."
  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, %{"username" => username}) do
    conn
    |> put_status(:moved_permanently)
    |> redirect(to: ~p"/sessions/#{username}/backlog")
  end
end
