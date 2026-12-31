defmodule PremiereEcouteWeb.Mcp.Components.Wantlist.SaveCurrentTrackVisibilityTest do
  # Mox expects no call: what the broadcaster plays must not even be read.
  use PremiereEcoute.DataCase, async: true

  import PremiereEcoute.AccountsFixtures

  alias Hermes.Server.Frame
  alias PremiereEcoute.Accounts.User
  alias PremiereEcouteWeb.Mcp.Components.Wantlist.SaveCurrentTrack

  defp save(broadcaster) do
    frame = Frame.assign(%Frame{}, :current_user, user_fixture())

    {:reply, response, _frame} =
      SaveCurrentTrack.execute(%{broadcaster_twitch_id: broadcaster.twitch.user_id}, frame)

    assert response.isError
    [%{"text" => text}] = response.content
    text
  end

  test "refuses a broadcaster who is only a viewer" do
    broadcaster = user_fixture(%{role: :viewer, twitch: %{user_id: "private-viewer"}})

    assert save(broadcaster) == "This user does not share what they are listening to."
  end

  test "refuses a streamer whose radio is private" do
    broadcaster = user_fixture(%{role: :streamer, twitch: %{user_id: "private-streamer"}})
    {:ok, broadcaster} = User.edit_user_profile(broadcaster, %{radio_settings: %{visibility: :private}})

    assert save(broadcaster) == "This user does not share what they are listening to."
  end
end
