defmodule PremiereEcoute.Wrapped.Cards.YourRoomsTest do
  use ExUnit.Case, async: true

  import PremiereEcoute.Wrapped.ListenFixtures

  alias PremiereEcoute.Wrapped.Card
  alias PremiereEcoute.Wrapped.Cards.YourRooms

  describe "compute/1" do
    test "keeps the streamer the viewer listened with the most" do
      listens = [
        album_listen(1, %{streamers: ["ana", "ben"]}),
        album_listen(2, %{streamers: ["ana"]}),
        album_listen(3, %{streamers: ["cy", "ana"]})
      ]

      assert %Card{type: :your_rooms, data: %{streamer: %{name: "ana", sessions: 3}}} = YourRooms.compute(listens)
    end

    test "counts the sessions of albums and singles" do
      listens = [
        album_listen(1, %{streamers: ["ana", "ana"]}),
        single_listen(2, %{streamers: ["ben"]}),
        single_listen(3, %{streamers: ["ben"]}),
        single_listen(4, %{streamers: ["ben"]})
      ]

      assert %Card{data: %{streamer: %{name: "ben", sessions: 3}}} = YourRooms.compute(listens)
    end

    test "leaves out the rated tracks, heard in the sessions of their album" do
      listens = [
        album_listen(1, %{streamers: ["ana", "ana"]}),
        album_listen(2, %{streamers: ["ben"]}),
        track_listen(2, "Song A", %{streamers: ["ben"]}),
        track_listen(2, "Song B", %{streamers: ["ben"]})
      ]

      assert %Card{data: %{streamer: %{name: "ana", sessions: 2}}} = YourRooms.compute(listens)
    end

    test "breaks a tie by name" do
      listens = [album_listen(1, %{streamers: ["zoe", "zoe"]}), album_listen(2, %{streamers: ["ana", "ana"]})]

      assert %Card{data: %{streamer: %{name: "ana"}}} = YourRooms.compute(listens)
    end

    test "takes its look and its sound from the last album" do
      listens = [album_listen(1, %{streamers: ["ana"]}), album_listen(2, %{streamers: ["ana"]})]

      assert %Card{appearance: %{cover_url: "https://i.scdn.co/image/2"}, previews: [%Card.Track{name: "Intro 2"}]} =
               YourRooms.compute(listens)
    end

    test "skips below two sessions with the same streamer" do
      assert YourRooms.compute([album_listen(1, %{streamers: ["ana"]}), album_listen(2, %{streamers: ["ben"]})]) == :skip
      assert YourRooms.compute([single_listen(1, %{streamers: ["ana"]}), single_listen(2, %{streamers: ["ana"]})]) != :skip
      assert YourRooms.compute([]) == :skip
    end
  end
end
