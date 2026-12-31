defmodule PremiereEcoute.Telemetry.McpMetrics do
  @moduledoc """
  PromEx plugin for the usage of the MCP server and of the OAuth flow leading to it.

  Counts only: no user or client identifier is used as a label.
  """

  use PromEx.Plugin

  @request [:premiere_ecoute, :mcp, :request]
  @registration [:premiere_ecoute, :oauth, :registration]
  @authorization [:premiere_ecoute, :oauth, :authorization]
  @disconnection [:premiere_ecoute, :oauth, :disconnection]
  @rate_limited [:premiere_ecoute, :http, :rate_limited]

  @type outcome :: :ok | :tool_error | :error | :unauthorized | :exception

  @doc """
  Records an MCP call. `name` must come from a closed set, never from the client as is.
  """
  @spec request(String.t(), String.t(), outcome(), non_neg_integer()) :: :ok
  def request(method, name, outcome, duration_ms),
    do: :telemetry.execute(@request, %{duration: duration_ms}, %{method: method, name: name, outcome: outcome})

  @doc "Records an OAuth client registration."
  @spec registration(:registered | :rejected) :: :ok
  def registration(result), do: :telemetry.execute(@registration, %{}, %{result: result})

  @doc "Records the answer of a user to the consent screen."
  @spec authorization(:approved | :denied) :: :ok
  def authorization(decision), do: :telemetry.execute(@authorization, %{}, %{decision: decision})

  @doc "Records a user disconnecting an application."
  @spec disconnection() :: :ok
  def disconnection, do: :telemetry.execute(@disconnection, %{}, %{})

  @doc "Records a request rejected by a rate limit."
  @spec rate_limited(String.t()) :: :ok
  def rate_limited(bucket), do: :telemetry.execute(@rate_limited, %{}, %{bucket: bucket})

  @impl true
  def event_metrics(_opts) do
    [
      Event.build(
        :premiere_ecoute_mcp_request,
        [
          counter(@request ++ [:count],
            event_name: @request,
            description: "MCP tool calls, prompt gets and resource reads",
            tags: [:method, :name, :outcome]
          ),
          distribution(@request ++ [:duration, :milliseconds],
            event_name: @request,
            measurement: :duration,
            description: "Duration of MCP calls",
            reporter_options: [buckets: [10, 50, 100, 500, 1_000, 2_500, 5_000]],
            tags: [:method, :name]
          )
        ]
      ),
      Event.build(
        :premiere_ecoute_oauth,
        [
          counter(@registration ++ [:count],
            event_name: @registration,
            description: "OAuth client registrations",
            tags: [:result]
          ),
          counter(@authorization ++ [:count],
            event_name: @authorization,
            description: "OAuth consent answers",
            tags: [:decision]
          ),
          counter(@disconnection ++ [:count], event_name: @disconnection, description: "Applications disconnected by users")
        ]
      ),
      Event.build(
        :premiere_ecoute_http_rate_limited,
        [
          counter(@rate_limited ++ [:count],
            event_name: @rate_limited,
            description: "Requests rejected by a rate limit",
            tags: [:bucket]
          )
        ]
      )
    ]
  end
end
