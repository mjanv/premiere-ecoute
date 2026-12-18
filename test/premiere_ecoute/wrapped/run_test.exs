defmodule PremiereEcoute.Wrapped.RunTest do
  use ExUnit.Case, async: true

  alias PremiereEcoute.Wrapped.Run

  defp tracks(scores),
    do: scores |> Enum.with_index(1) |> Enum.map(fn {score, n} -> %{number: n, name: "T#{n}", score: score} end)

  describe "best/1" do
    test "keeps the best three consecutive tracks" do
      assert %{tracks: tracks, average: average, spread: +0.0} = Run.best(tracks([5.0, 9.0, 9.0, 9.0, 4.0]))
      assert Enum.map(tracks, & &1.name) == ~w(T2 T3 T4)
      assert average == 9.0
    end

    test "prefers an even run to one with a weak track and the same average" do
      even = tracks([8.0, 8.0, 8.0, 1.0, 10.0, 10.0, 4.0])

      assert %{tracks: [%{name: "T1"} | _]} = Run.best(even)
    end

    test "lets a run with a slightly weaker track beat a flat but middling one" do
      # 9, 8, 10 (9.0 ± 0.82 -> 8.59) against 8.5, 8.5, 8.5 (8.5)
      assert %{tracks: [%{name: "T1"} | _]} = Run.best(tracks([9.0, 8.0, 10.0, 1.0, 8.5, 8.5, 8.5]))
    end

    test "needs consecutive numbers, whatever the order given" do
      gap = [%{number: 1, name: "A", score: 9.0}, %{number: 2, name: "B", score: 9.0}, %{number: 4, name: "D", score: 9.0}]

      assert Run.best(gap) == nil
      assert %{tracks: tracks} = Run.best(Enum.reverse(tracks([7.0, 7.0, 7.0])))
      assert Enum.map(tracks, & &1.number) == [1, 2, 3]
    end

    test "gives a tie to the earlier run" do
      assert %{tracks: [%{name: "T1"} | _]} = Run.best(tracks([8.0, 8.0, 8.0, 8.0]))
    end

    test "takes runs of the length given" do
      assert %{tracks: tracks, average: 9.0} = Run.best(tracks([2.0, 9.0, 8.0, 10.0, 9.0, 9.0, 1.0]), 5)
      assert Enum.map(tracks, & &1.number) == [2, 3, 4, 5, 6]
      assert Run.best(tracks([9.0, 9.0, 9.0, 9.0]), 5) == nil
    end

    test "is nil with fewer than three tracks" do
      assert Run.best(tracks([9.0, 9.0])) == nil
      assert Run.best([]) == nil
    end
  end

  describe "stats/1" do
    test "gives the mean and the population standard deviation" do
      assert Run.stats([2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0]) == {5.0, 2.0}
      assert Run.stats([]) == {0.0, 0.0}
    end
  end
end
