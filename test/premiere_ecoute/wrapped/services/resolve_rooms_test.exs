defmodule PremiereEcoute.Wrapped.Services.ResolveRoomsTest do
  use PremiereEcoute.DataCase, async: true

  import PremiereEcoute.Wrapped.WrappedFixtures

  alias PremiereEcoute.Apis.Streaming.TwitchApi.Mock, as: TwitchApi
  alias PremiereEcoute.Wrapped.Appearance
  alias PremiereEcoute.Wrapped.Card
  alias PremiereEcoute.Wrapped.Services.ResolveRooms

  @year Date.utc_today().year
  @avatar "https://static-cdn.jtvnw.net/jtv_user_pictures/ana-profile_image-300x300.png"

  setup :verify_on_exit!

  setup do
    {:ok, streamer: user_fixture(%{role: :streamer, username: "ana", twitch: %{user_id: "1234"}})}
  end

  defp rooms(sessions, name \\ "ana") do
    %Card{type: :your_rooms, appearance: %Appearance{}, data: %{streamer: %{name: name, sessions: sessions}}}
  end

  describe "resolve/2" do
    test "adds the sessions of the streamer during the year, the share the viewer attended and the avatar", %{
      streamer: streamer
    } do
      for n <- 1..4, do: listened(streamer, n, ["7"])
      expect(TwitchApi, :get_user, fn "1234" -> {:ok, %{"profile_image_url" => @avatar}} end)

      assert [%Card{data: %{streamer: streamer}}] = ResolveRooms.resolve([rooms(3)], @year)
      assert streamer == %{name: "ana", sessions: 3, total: 4, share: 75, avatar_url: @avatar}
    end

    test "rounds the share", %{streamer: streamer} do
      for n <- 1..3, do: listened(streamer, n, ["7"])
      stub(TwitchApi, :get_user, fn _ -> {:ok, nil} end)

      assert [%Card{data: %{streamer: %{share: 67}}}] = ResolveRooms.resolve([rooms(2)], @year)
    end

    test "never goes above 100%", %{streamer: streamer} do
      listened(streamer, 1, ["7"])
      stub(TwitchApi, :get_user, fn _ -> {:ok, nil} end)

      assert [%Card{data: %{streamer: %{total: 1, share: 100}}}] = ResolveRooms.resolve([rooms(2)], @year)
    end

    test "keeps the card without avatar when Twitch fails", %{streamer: streamer} do
      for n <- 1..2, do: listened(streamer, n, ["7"])
      expect(TwitchApi, :get_user, fn _ -> {:error, :timeout} end)

      assert [%Card{data: %{streamer: %{share: 100, avatar_url: nil}}}] = ResolveRooms.resolve([rooms(2)], @year)
    end

    test "keeps the card without share nor avatar for an unknown streamer" do
      assert [%Card{data: %{streamer: streamer}}] = ResolveRooms.resolve([rooms(2, "nobody")], @year)
      assert streamer == %{name: "nobody", sessions: 2, total: nil, share: nil, avatar_url: nil}
    end

    test "leaves the other cards alone" do
      card = %Card{type: :top_album, appearance: %Appearance{}, data: %{album: %{name: "Album 1"}}}

      assert ResolveRooms.resolve([card], @year) == [card]
    end
  end
end
