defmodule PremiereEcoute.Wrapped.Cards.NextSinglesTest do
  use ExUnit.Case, async: true

  import PremiereEcoute.Wrapped.ListenFixtures

  alias PremiereEcoute.Wrapped.Card
  alias PremiereEcoute.Wrapped.Cards.NextSingles

  describe "compute/1" do
    test "keeps the singles ranked 2 to 5 with their scores" do
      listens = for n <- 1..7, do: single_listen(n, %{score: n * 1.0})

      assert %Card{type: :next_singles, data: %{singles: singles}} = NextSingles.compute(listens)

      assert Enum.map(singles, &{&1.name, &1.score}) == [
               {"Single 6", 6.0},
               {"Single 5", 5.0},
               {"Single 4", 4.0},
               {"Single 3", 3.0}
             ]

      assert hd(singles) == %{name: "Single 6", artist: "Artist 6", cover_url: "https://i.scdn.co/image/6", score: 6.0}
    end

    test "takes its look from the second single and plays the singles in order" do
      listens = for n <- 1..3, do: single_listen(n, %{score: n * 1.0})

      assert %Card{appearance: appearance, previews: previews} = NextSingles.compute(listens)
      assert appearance.cover_url == "https://i.scdn.co/image/2"
      assert previews == [%Card.Track{artist: "Artist 2", name: "Single 2"}, %Card.Track{artist: "Artist 1", name: "Single 1"}]
    end

    test "ignores albums, tracks and singles without score" do
      listens = [
        album_listen(1, %{score: 10.0}),
        track_listen(1, "Song", %{score: 10.0}),
        single_listen(1, %{score: 9.0}),
        single_listen(2, %{score: 8.0}),
        single_listen(3, %{score: 7.0}),
        single_listen(4)
      ]

      assert %Card{data: %{singles: singles}} = NextSingles.compute(listens)
      assert Enum.map(singles, & &1.name) == ["Single 2", "Single 3"]
    end

    test "skips with fewer than 3 scored singles" do
      assert NextSingles.compute([single_listen(1, %{score: 9.0}), single_listen(2, %{score: 8.0})]) == :skip
      assert NextSingles.compute([]) == :skip
    end
  end
end
