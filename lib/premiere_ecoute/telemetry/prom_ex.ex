defmodule PremiereEcoute.Telemetry.PromEx do
  @moduledoc """
  PromEx telemetry configuration.

  Configures Prometheus metrics collection and Grafana dashboards for monitoring application, BEAM VM, Phoenix, Ecto, and LiveView metrics.
  """

  use PromEx, otp_app: :premiere_ecoute

  alias PromEx.Plugins

  @impl true
  def plugins do
    [
      {Plugins.Application, deps: []},
      Plugins.Beam,
      {Plugins.Phoenix, router: PremiereEcouteWeb.Router, endpoint: PremiereEcouteWeb.Endpoint},
      Plugins.Ecto,
      Plugins.Oban,
      Plugins.PhoenixLiveView,
      PremiereEcoute.Telemetry.ApiMetrics,
      PremiereEcoute.Telemetry.McpMetrics,
      PremiereEcoute.Telemetry.PodcastMetrics
    ]
  end

  @impl true
  def dashboard_assigns do
    [
      datasource_id: "grafanacloud-mjanv-prom",
      default_selected_interval: "15s"
    ]
  end

  @impl true
  def dashboards do
    [
      {:prom_ex, "application.json"},
      {:prom_ex, "beam.json"},
      {:prom_ex, "ecto.json"},
      {:prom_ex, "oban.json"},
      {:prom_ex, "phoenix.json"},
      {:prom_ex, "phoenix_live_view.json"},
      {:premiere_ecoute, "/dashboards/premiere_ecoute.json"},
      {:premiere_ecoute, "/dashboards/logs.json"}
    ]
  end
end
