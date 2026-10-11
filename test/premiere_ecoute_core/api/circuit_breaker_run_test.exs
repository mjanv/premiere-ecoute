defmodule PremiereEcouteCore.Api.CircuitBreakerRunTest do
  use ExUnit.Case, async: false

  alias PremiereEcouteCore.Api
  alias PremiereEcouteCore.Api.CircuitBreaker
  alias PremiereEcouteCore.Cache

  setup do
    start_supervised({Cache, name: :rate_limits})
    api = :"breaker_test_#{System.unique_integer([:positive])}"
    on_exit(fn -> CircuitBreaker.down(api) end)
    {:ok, api: api}
  end

  defp call(api, status, body, headers \\ []) do
    [
      url: "http://breaker.test/",
      retry: false,
      adapter: fn request -> {request, Req.Response.new(status: status, body: body, headers: headers)} end
    ]
    |> Req.new()
    |> CircuitBreaker.run(api: api)
    |> Req.get()
  end

  describe "run/2" do
    test "halts with an error after a JSON 429 body was received", %{api: api} do
      body = %{"error" => %{"status" => 429, "message" => "slow down"}}

      assert {:ok, %{status: 429}} = call(api, 429, body, [{"retry-after", "30"}])
      assert {:error, %RuntimeError{message: message}} = call(api, 200, %{})
      assert message =~ "429"
    end

    test "does not open on a single 503", %{api: api} do
      assert {:ok, %{status: 503}} = call(api, 503, "")
      assert {:ok, %{status: 200}} = call(api, 200, %{})
    end

    test "opens after consecutive 503 responses", %{api: api} do
      for _ <- 1..3, do: call(api, 503, "")
      assert {:error, %RuntimeError{}} = call(api, 200, %{})
    end

    test "a success resets the 503 count", %{api: api} do
      for _ <- 1..2, do: call(api, 503, "")
      call(api, 200, %{})
      for _ <- 1..2, do: call(api, 503, "")
      assert {:ok, %{status: 200}} = call(api, 200, %{})
    end
  end

  describe "Api.retry/2" do
    test "gives up when Retry-After is long" do
      response = Req.Response.new(status: 429, headers: [{"retry-after", "3600"}])
      refute Api.retry(Req.new(method: :get), response)
    end

    test "retries after a short Retry-After" do
      response = Req.Response.new(status: 429, headers: [{"retry-after", "1"}])
      assert {:delay, 1_000} = Api.retry(Req.new(method: :get), response)
    end

    test "does not retry non-GET requests" do
      refute Api.retry(Req.new(method: :post), Req.Response.new(status: 503))
    end
  end
end
