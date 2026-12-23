defmodule PremiereEcouteWeb.HealthControllerTest do
  use PremiereEcouteWeb.ConnCase, async: true

  describe "GET /health" do
    test "returns 200 and the state of each dependency", %{conn: conn} do
      conn = get(conn, ~p"/health")

      assert %{"status" => "pass", "version" => version, "uptime_s" => uptime, "timestamp" => timestamp, "checks" => checks} =
               json_response(conn, 200)

      assert version == PremiereEcoute.version()
      assert is_integer(uptime)
      assert {:ok, _, 0} = DateTime.from_iso8601(timestamp)

      assert checks == %{
               "application" => %{"status" => "pass"},
               "database" => %{"status" => "pass"},
               "event_store" => %{"status" => "pass"},
               "oban" => %{"status" => "pass"}
             }

      assert get_resp_header(conn, "cache-control") == ["no-store"]
    end
  end

  describe "GET /health/live" do
    test "returns 200 without checking the dependencies", %{conn: conn} do
      conn = get(conn, ~p"/health/live")

      assert json_response(conn, 200) == %{"status" => "pass"}
      assert get_resp_header(conn, "cache-control") == ["no-store"]
    end
  end
end

defmodule PremiereEcouteWeb.HealthControllerUnavailableTest do
  # No DataCase on purpose: without a sandbox owner, the queries of the repository fail for real.
  use ExUnit.Case, async: true

  import Phoenix.ConnTest

  @endpoint PremiereEcouteWeb.Endpoint

  test "GET /health returns 503 without the reason when the database is unavailable" do
    body = build_conn() |> get("/health") |> json_response(503)

    assert body["status"] == "fail"
    assert body["checks"]["database"] == %{"status" => "fail"}
    assert body["checks"]["event_store"] == %{"status" => "pass"}
  end

  test "GET /health/live returns 200 when the database is unavailable" do
    assert build_conn() |> get("/health/live") |> json_response(200) == %{"status" => "pass"}
  end
end
