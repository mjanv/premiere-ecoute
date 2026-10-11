defmodule PremiereEcouteCore.Api.CircuitBreaker do
  @moduledoc """
  Circuit breaker for outbound API requests.

  Integrates as a pair of Req steps: a pre-request step that halts the request when the target API is currently rate-limited, and a post-response step that opens the circuit on HTTP 429 by storing a string reason in the `:rate_limits` cache with a TTL derived from the `retry-after` header (defaulting to 60 seconds). HTTP 503 only opens the circuit after several consecutive failures within a short window, so one flaky response does not block every user. Once the TTL expires the circuit closes automatically and requests resume.
  """

  alias PremiereEcouteCore.Cache

  @cache :rate_limits
  @status_codes [429]
  @transient_error_codes [503]
  @transient_ttl_seconds 30
  @transient_threshold 3

  @doc """
  Attaches the circuit breaker steps to a request. The request is halted while the API circuit is open.
  """
  @spec run(Req.Request.t(), Keyword.t()) :: Req.Request.t()
  def run(request, opts \\ []) do
    request
    |> Req.Request.prepend_request_steps(circuit_breaker: fn request -> maybe_halt(request, opts) end)
    |> Req.Request.append_response_steps(circuit_breaker: fn {request, response} -> maybe_open({request, response}, opts) end)
  end

  defp maybe_halt(request, opts) do
    case Cache.get(@cache, opts[:api]) do
      {:ok, nil} -> request
      {:ok, reason} -> Req.Request.halt(request, RuntimeError.exception(reason_message(reason)))
      {:error, _} -> request
    end
  end

  defp maybe_open({request, %{status: status} = response}, opts) do
    cond do
      status in @status_codes ->
        retry_after = retry_after_seconds(hd(response.headers["retry-after"] || ["60"]))
        Cache.put(@cache, opts[:api], rate_limit_reason(response.body, status), expire: retry_after * 1_000)

      status in @transient_error_codes ->
        count_failure(opts[:api], status)

      true ->
        reset_failures(opts[:api])
    end

    {request, response}
  end

  # A plain-text body is the API's own explanation; a decoded JSON body is not a valid exception message.
  defp rate_limit_reason(body, _status) when is_binary(body) and body != "", do: body
  defp rate_limit_reason(_body, status), do: "rate limited (#{status})"

  defp reason_message(reason) when is_binary(reason), do: reason
  defp reason_message(reason), do: inspect(reason)

  # Consecutive transient failures are counted under a `{:failures, api}` key, expiring with the window.
  defp count_failure(api, status) do
    key = {:failures, api}

    count =
      case Cache.get(@cache, key) do
        {:ok, count} when is_integer(count) -> count + 1
        _ -> 1
      end

    if count >= @transient_threshold do
      Cache.del(@cache, key)
      Cache.put(@cache, api, "service unavailable (#{status})", expire: @transient_ttl_seconds * 1_000)
    else
      Cache.put(@cache, key, count, expire: @transient_ttl_seconds * 1_000)
    end
  end

  defp reset_failures(api) do
    case Cache.get(@cache, {:failures, api}) do
      {:ok, count} when is_integer(count) -> Cache.del(@cache, {:failures, api})
      _ -> :ok
    end
  end

  @doc """
  Parses a Retry-After header value into a delay in seconds.

  RFC 7231 §7.1.3 allows Retry-After to be either delay-seconds (e.g. "120") or an HTTP-date
  (e.g. "Fri, 31 Dec 1999 23:59:59 GMT"). Falls back to 60 seconds if the value is neither.
  """
  @spec retry_after_seconds(String.t()) :: integer()
  def retry_after_seconds(value) do
    case Integer.parse(value) do
      {seconds, ""} ->
        seconds

      _ ->
        case Timex.parse(value, "{RFC1123}") do
          {:ok, retry_at} -> max(DateTime.diff(retry_at, DateTime.utc_now(), :second), 0)
          _ -> 60
        end
    end
  end

  @doc """
  Simulates an incident by opening the circuit of an API for `ttl` seconds.
  """
  @spec up(atom(), non_neg_integer()) :: term()
  def up(api, ttl \\ 10), do: Cache.put(@cache, api, "simulated incident", expire: ttl * 1_000)

  @doc """
  Closes the circuit of an API.
  """
  @spec down(atom()) :: term()
  def down(api), do: Cache.del(@cache, api)
end
