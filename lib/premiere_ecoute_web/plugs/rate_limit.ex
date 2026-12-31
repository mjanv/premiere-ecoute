defmodule PremiereEcouteWeb.Plugs.RateLimit do
  @moduledoc """
  Fixed window rate limit of one minute on a route.

  Options:

    * `:bucket` - name of the budget, shared by the routes using the same one
    * `:limit` - requests allowed per minute
    * `:by` - `:ip` (default) or `:user`, the `current_user` assigned by an earlier plug

  Over the limit returns 429 with a `Retry-After` header.
  """

  import Plug.Conn

  alias PremiereEcoute.Apis.RateLimit.RateLimiter
  alias PremiereEcoute.Telemetry.McpMetrics

  @window_ms 60_000

  @doc false
  @spec init(keyword()) :: map()
  def init(opts),
    do: %{bucket: Keyword.fetch!(opts, :bucket), limit: Keyword.fetch!(opts, :limit), by: Keyword.get(opts, :by, :ip)}

  @doc """
  Halts the request when the caller used up its budget.
  """
  @spec call(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def call(conn, %{bucket: bucket, limit: limit, by: by}) do
    if allowed?("#{bucket}:#{key(conn, by)}", limit) do
      conn
    else
      McpMetrics.rate_limited(bucket)

      conn
      |> put_resp_header("retry-after", Integer.to_string(div(@window_ms, 1000)))
      |> send_resp(429, "Too Many Requests")
      |> halt()
    end
  end

  # Fail open: an unavailable limiter must not take the routes down.
  defp allowed?(key, limit) do
    match?({:allow, _count}, RateLimiter.hit(key, @window_ms, limit))
  rescue
    _ -> true
  catch
    :exit, _ -> true
  end

  defp key(%Plug.Conn{assigns: %{current_user: %{id: id}}}, :user), do: id
  defp key(%Plug.Conn{remote_ip: ip}, _by), do: ip |> :inet.ntoa() |> to_string()
end
