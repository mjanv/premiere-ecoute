defmodule PremiereEcouteWeb.Player.DownloadControllerTest do
  use PremiereEcouteWeb.ConnCase, async: true

  @releases "https://github.com/mjanv/premiere-ecoute/releases/latest/download"

  describe "GET /download/player" do
    test "redirects to the latest installer", %{conn: conn} do
      conn = get(conn, ~p"/download/player")

      assert redirected_to(conn, 302) == "#{@releases}/premiere-ecoute-player-setup.exe"
    end
  end

  describe "GET /player/latest.json" do
    test "redirects to the update manifest of the latest release", %{conn: conn} do
      conn = get(conn, ~p"/player/latest.json")

      assert redirected_to(conn, 302) == "#{@releases}/player-latest.json"
    end
  end
end
