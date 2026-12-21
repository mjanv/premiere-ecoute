defmodule PremiereEcoute.Wrapped.Cards.NextTracksTest do
  use ExUnit.Case, async: true

  import PremiereEcoute.Wrapped.ListenFixtures

  alias PremiereEcoute.Wrapped.Card
  alias PremiereEcoute.Wrapped.Cards.NextTracks

  describe "compute/1" do
    test "keeps one track per album, ranked 1 to 5" do
      listens = [
        track_listen(1, "A1", %{score: 10.0, chat_score: 5.0}),
        track_listen(1, "A2", %{score: 10.0, chat_score: 8.0}),
        track_listen(2, "B1", %{score: 10.0, chat_score: 9.0}),
        track_listen(3, "C1", %{score: 9.0}),
        track_listen(3, "C2", %{score: 3.0}),
        track_listen(4, "D1", %{score: 7.0})
      ]

      assert %Card{type: :next_tracks, data: %{tracks: tracks}} = NextTracks.compute(listens)

      assert Enum.map(tracks, &{&1.name, &1.album}) == [
               {"B1", "Album 2"},
               {"A2", "Album 1"},
               {"C1", "Album 3"},
               {"D1", "Album 4"}
             ]
    end

    test "takes its look from the first track and plays the tracks in order" do
      listens = for n <- 1..3, do: track_listen(n, "T#{n}", %{score: n * 1.0})

      assert %Card{appearance: appearance, previews: previews} = NextTracks.compute(listens)
      assert appearance.cover_url == "https://i.scdn.co/image/3"
      assert Enum.map(previews, &{&1.artist, &1.name}) == [{"Artist 3", "T3"}, {"Artist 2", "T2"}, {"Artist 1", "T1"}]
    end

    test "shows one track with one album and five with more" do
      one = [track_listen(1, "T1", %{score: 8.0})]
      eight = for n <- 1..8, do: track_listen(n, "T#{n}", %{score: n * 1.0})

      assert %Card{data: %{tracks: [%{name: "T1"}]}} = NextTracks.compute(one)
      assert %Card{data: %{tracks: tracks}} = NextTracks.compute(eight)
      assert Enum.map(tracks, & &1.name) == ~w(T8 T7 T6 T5 T4)
    end

    test "skips without a rated track" do
      assert NextTracks.compute([album_listen(1, %{score: 9.0})]) == :skip
      assert NextTracks.compute([]) == :skip
    end
  end
end
