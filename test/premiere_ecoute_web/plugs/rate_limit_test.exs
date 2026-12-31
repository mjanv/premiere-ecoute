defmodule PremiereEcouteWeb.Plugs.RateLimitTest do
  @moduledoc false

  # The limiter is not started in the test environment, and its name is global.
  use PremiereEcouteWeb.ConnCase, async: false

  alias PremiereEcoute.Apis.RateLimit.RateLimiter
  alias PremiereEcouteWeb.Plugs.RateLimit

  setup do
    start_supervised!(RateLimiter)
    :ok
  end

  # Each test draws its own bucket: the counters outlive a test.
  defp opts(extra), do: RateLimit.init([bucket: "test-#{System.unique_integer([:positive])}", limit: 2] ++ extra)

  defp hit(opts, fields), do: RateLimit.call(struct(build_conn(), fields), opts)

  test "answers 429 once the budget is used up" do
    opts = opts([])

    refute hit(opts, []).halted
    refute hit(opts, []).halted

    conn = hit(opts, [])
    assert conn.halted
    assert conn.status == 429
    assert get_resp_header(conn, "retry-after") == ["60"]
  end

  test "counts each address on its own" do
    opts = opts([])
    for _ <- 1..3, do: hit(opts, remote_ip: {203, 0, 113, 1})

    assert hit(opts, remote_ip: {203, 0, 113, 1}).halted
    refute hit(opts, remote_ip: {203, 0, 113, 2}).halted
  end

  test "counts each user on its own, whatever the address" do
    opts = opts(by: :user)
    for _ <- 1..3, do: hit(opts, assigns: %{current_user: %{id: 1}})

    assert hit(opts, assigns: %{current_user: %{id: 1}}).halted
    refute hit(opts, assigns: %{current_user: %{id: 2}}).halted
  end

  test "protects client registration" do
    register = fn ->
      %{build_conn() | remote_ip: {192, 0, 2, 44}}
      |> post(~p"/oauth/register", %{"client_name" => "App", "redirect_uris" => "invalid"})
    end

    for _ <- 1..30, do: assert(register.().status == 400)
    assert register.().status == 429
  end
end
