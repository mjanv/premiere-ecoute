defmodule PremiereEcouteWeb.HealthController do
  @moduledoc """
  Health check endpoints.

  `/health` tells if the application can serve traffic (readiness) and `/health/live` if the process answers at all (liveness).
  """

  use PremiereEcouteWeb, :controller

  alias PremiereEcoute.Health

  @doc """
  Returns the readiness of the application.

  Responds with 200 when every critical dependency is available and 503 otherwise, with the status of each check, the deployed version and the uptime of the VM.
  """
  @spec index(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index(conn, _params) do
    {status, checks} = Health.check()
    {uptime_ms, _} = :erlang.statistics(:wall_clock)

    conn
    |> put_resp_header("cache-control", "no-store")
    |> put_status(http_status(status))
    |> json(%{
      status: status,
      version: PremiereEcoute.version(),
      uptime_s: div(uptime_ms, 1000),
      timestamp: DateTime.utc_now(),
      checks: Map.new(checks, fn {name, status} -> {name, %{status: status}} end)
    })
  end

  @doc """
  Returns 200 as long as the VM answers, whatever the state of its dependencies.
  """
  @spec live(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def live(conn, _params) do
    conn
    |> put_resp_header("cache-control", "no-store")
    |> json(%{status: :pass})
  end

  defp http_status(:pass), do: :ok
  defp http_status(:fail), do: :service_unavailable
end
