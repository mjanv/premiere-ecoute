defmodule PremiereEcouteWeb.Plugs.ClientIpTest do
  @moduledoc false

  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias PremiereEcouteWeb.Plugs.ClientIp

  defp remote_ip(peer, forwarded) do
    conn = %{conn(:get, "/") | remote_ip: peer}
    conn = if forwarded, do: put_req_header(conn, "x-forwarded-for", forwarded), else: conn
    ClientIp.call(conn, []).remote_ip
  end

  test "takes the address appended by the local proxy" do
    assert remote_ip({127, 0, 0, 1}, "203.0.113.7") == {203, 0, 113, 7}
    assert remote_ip({127, 0, 0, 1}, "10.0.0.1, 203.0.113.7") == {203, 0, 113, 7}
    assert remote_ip({0, 0, 0, 0, 0, 0, 0, 1}, "2001:db8::1") == {8193, 3512, 0, 0, 0, 0, 0, 1}
  end

  test "ignores the header of a direct connection" do
    assert remote_ip({198, 51, 100, 2}, "203.0.113.7") == {198, 51, 100, 2}
  end

  test "keeps the peer address without a usable header" do
    assert remote_ip({127, 0, 0, 1}, nil) == {127, 0, 0, 1}
    assert remote_ip({127, 0, 0, 1}, "not-an-address") == {127, 0, 0, 1}
  end
end
