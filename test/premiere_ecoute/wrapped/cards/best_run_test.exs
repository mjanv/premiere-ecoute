defmodule PremiereEcoute.Wrapped.Cards.BestRunTest do
  use ExUnit.Case, async: true

  import PremiereEcoute.Wrapped.ListenFixtures

  alias PremiereEcoute.Wrapped.Card
  alias PremiereEcoute.Wrapped.Cards.BestRun

  # Tracks 1, 2, 3... of album `n` with the given scores
  defp album_tracks(n, scores, attrs \\ %{}) do
    scores
    |> Enum.with_index(1)
    |> Enum.map(fn {score, number} -> track_listen(n, "#{n}.#{number}", Map.merge(%{score: score, number: number}, attrs)) end)
  end

  describe "compute/1" do
    test "shows the best run of five consecutive tracks, with its album" do
      listens = album_tracks(1, [5.0, 4.0, 6.0, 5.0, 4.0]) ++ album_tracks(2, [6.0, 9.0, 10.0, 9.0, 9.0, 10.0, 3.0])

      assert %Card{type: :best_run, data: data, appearance: appearance, previews: previews} = BestRun.compute(listens)
      assert data.album == %{name: "Album 2", artist: "Artist 2", cover_url: "https://i.scdn.co/image/2"}
      assert Enum.map(data.tracks, & &1.number) == [2, 3, 4, 5, 6]
      assert hd(data.tracks) == %{number: 2, name: "2.2", score: 9.0}
      assert_in_delta data.average, 9.4, 0.01
      assert appearance.cover_url == "https://i.scdn.co/image/2"
      assert Enum.map(previews, &{&1.artist, &1.name}) == for(n <- 2..6, do: {"Artist 2", "2.#{n}"})
    end

    test "skips a run less than a point above the viewer's average" do
      listens = album_tracks(1, [7.0, 8.0, 7.0, 8.0, 6.0, 7.0, 8.0])

      assert BestRun.compute(listens) == :skip
    end

    test "skips a viewer who gives every track about the same score" do
      listens = album_tracks(1, [8.0, 8.0, 8.0, 8.0, 8.0]) ++ album_tracks(2, [8.0, 7.0, 8.0, 8.0, 8.0])

      assert BestRun.compute(listens) == :skip
    end

    test "falls back to three tracks without five consecutive ones" do
      listens = album_tracks(1, [4.0, 10.0, 9.0, 10.0]) ++ album_tracks(2, [1.0, 2.0, 1.0, 2.0])

      assert %Card{data: %{tracks: tracks, album: %{name: "Album 1"}}} = BestRun.compute(listens)
      assert Enum.map(tracks, & &1.number) == [2, 3, 4]
    end

    test "falls back to three tracks when no run of five stands out" do
      # Five in a row average 6.6, less than a point above the viewer's 6.0; three in a row average 9.0
      listens = album_tracks(1, [3.0, 9.0, 9.0, 9.0, 3.0]) ++ album_tracks(2, [5.0, 6.0, 5.0, 6.0, 5.0])

      assert %Card{data: %{tracks: tracks}} = BestRun.compute(listens)
      assert Enum.map(tracks, & &1.number) == [2, 3, 4]
    end

    test "skips without three consecutive scored tracks" do
      listens = album_tracks(1, [10.0, 10.0]) ++ album_tracks(2, [1.0, 2.0])

      assert BestRun.compute(listens) == :skip
      assert BestRun.compute([]) == :skip
    end

    test "gives a tie between albums to the most recent vote" do
      listens =
        album_tracks(1, [10.0, 10.0, 10.0, 10.0, 10.0], %{voted_at: at(3)}) ++
          album_tracks(2, [10.0, 10.0, 10.0, 10.0, 10.0], %{voted_at: at(9)}) ++ album_tracks(3, [2.0, 3.0, 1.0, 4.0, 2.0])

      assert %Card{data: %{album: %{name: "Album 2"}}} = BestRun.compute(listens)
    end
  end
end
