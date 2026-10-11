defmodule PremiereEcouteWeb.UserSocketTest do
  use PremiereEcouteWeb.ChannelCase

  test "the unauthenticated sessions lobby channel no longer exists" do
    {:ok, socket} = connect(PremiereEcouteWeb.UserSocket, %{})

    assert_raise RuntimeError, ~r/no channel found for topic "sessions:lobby"/, fn ->
      subscribe_and_join(socket, "sessions:lobby", %{})
    end
  end
end
