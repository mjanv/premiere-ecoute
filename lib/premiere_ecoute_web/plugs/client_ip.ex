defmodule PremiereEcouteWeb.Plugs.ClientIp do
  @moduledoc """
  Sets `conn.remote_ip` to the address of the client behind the reverse proxy.

  Production runs behind Traefik on the same host: without this, every request comes from the
  loopback address and the per-IP rate limits are a single budget shared by everyone.
  `X-Forwarded-For` is only read on a connection from the loopback address, and only its last
  entry, the one appended by the proxy: the earlier ones are whatever the client sent.
  """

  @doc false
  @spec init(term()) :: term()
  def init(opts), do: opts

  @doc """
  Replaces the loopback `remote_ip` with the last address of `X-Forwarded-For`, when there is one.
  """
  @spec call(Plug.Conn.t(), term()) :: Plug.Conn.t()
  def call(%Plug.Conn{remote_ip: ip} = conn, _opts) do
    if loopback?(ip), do: forwarded(conn), else: conn
  end

  defp loopback?({127, _, _, _}), do: true
  defp loopback?({0, 0, 0, 0, 0, 0, 0, 1}), do: true
  defp loopback?(_ip), do: false

  defp forwarded(conn) do
    with [_ | _] = headers <- Plug.Conn.get_req_header(conn, "x-forwarded-for"),
         last = headers |> List.last() |> String.split(",") |> List.last() |> String.trim(),
         {:ok, ip} <- :inet.parse_strict_address(String.to_charlist(last)) do
      %{conn | remote_ip: ip}
    else
      _ -> conn
    end
  end
end
