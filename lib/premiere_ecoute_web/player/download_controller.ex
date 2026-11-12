defmodule PremiereEcouteWeb.Player.DownloadController do
  @moduledoc """
  Stable URLs for the desktop player, redirecting to the assets of the latest GitHub release.

  `/download/player` is the first download (linked from the account page). `/player/latest.json`
  is what an installed player polls to update itself. Both indirections let the hosting move
  without touching an installed player.
  """

  use PremiereEcouteWeb, :controller

  @releases "https://github.com/mjanv/premiere-ecoute/releases/latest/download"

  @doc "Redirects to the latest installer."
  @spec installer(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def installer(conn, _params), do: redirect(conn, external: "#{@releases}/premiere-ecoute-player-setup.exe")

  @doc "Redirects to the update manifest of the latest release."
  @spec manifest(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def manifest(conn, _params), do: redirect(conn, external: "#{@releases}/player-latest.json")
end
