defmodule PremiereEcouteWeb.Supervisor do
  @moduledoc """
  Premiere Ecoute Web service

  Started after the backend. PubSub and Presence are started by the application.
  """

  use PremiereEcouteCore.Supervisor,
    children: [
      PremiereEcouteWeb.Telemetry,
      PremiereEcouteWeb.Endpoint,
      PremiereEcouteWeb.Mcp.Supervisor
    ]
end
