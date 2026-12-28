defmodule PremiereEcoute.Wrapped.MusicFridayTest do
  use ExUnit.Case, async: true

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Wrapped.MusicFriday

  @flonflon %User{twitch: %{user_id: "468884133"}}

  # What the file of the year says, to check the year against it rather than against figures that change with it
  setup_all do
    file = :premiere_ecoute |> Application.app_dir("priv/wrapped/music_friday_2026.json") |> File.read!() |> Jason.decode!()

    picks =
      for track <- file["tracks"] do
        artists = track["artists"] |> Enum.map(&Enum.at(file["artists"], &1)) |> Enum.filter(& &1["artist"])
        %{friday: track["friday"], artists: artists}
      end

    fridays =
      picks
      |> Enum.flat_map(fn pick -> Enum.map(pick.artists, &{&1["name"], pick.friday}) end)
      |> Enum.uniq()
      |> Enum.frequencies_by(&elem(&1, 0))

    {:ok, selection: file, picks: picks, fridays: fridays, year: MusicFriday.build(@flonflon, 2026)}
  end

  defp filtered(year, filter), do: for(track <- year.tracks, filter in track.filters, do: track.index)

  defp picked(picks, condition), do: for({pick, index} <- Enum.with_index(picks), condition.(pick.artists), do: index)

  describe "build/2" do
    test "gives nothing to another streamer, nor to one without a Twitch account" do
      assert MusicFriday.build(%User{twitch: %{user_id: "1"}}, 2026) == nil
      assert MusicFriday.build(%User{twitch: nil}, 2026) == nil
    end

    test "gives nothing for a year without a selection" do
      assert MusicFriday.build(@flonflon, 2020) == nil
    end

    test "gives every track of the selection, in the order of the Fridays", %{year: year, selection: selection} do
      assert Enum.map(year.tracks, & &1.name) == Enum.map(selection["tracks"], & &1["name"])
      assert Enum.map(year.tracks, & &1.index) == Enum.to_list(0..(year.totals.tracks - 1))

      assert Enum.sort_by(year.tracks, & &1.friday) == year.tracks
      assert Enum.sort(year.fridays, Date) == year.fridays
      assert Enum.all?(year.fridays, &(Date.day_of_week(&1) == 5))
    end

    test "ranks the regulars by the number of Fridays they were picked on", %{year: year, fridays: fridays} do
      assert length(year.regulars) == 8
      assert Enum.map(year.regulars, & &1.fridays) == fridays |> Map.values() |> Enum.sort(:desc) |> Enum.take(8)
      assert Enum.all?(year.regulars, &(&1.fridays == fridays[&1.name]))
    end

    test "ranks the artists with fewer than 50,000 followers apart", %{year: year} do
      assert length(year.little_known) == 6
      assert Enum.all?(year.little_known, &(&1.followers < 50_000))
      assert Enum.sort_by(year.little_known, &{-&1.fridays, &1.followers}) == year.little_known
      refute "Tom Rowlands" in Enum.map(year.little_known, & &1.name)
    end

    test "finds the shortest and the longest tracks", %{year: year} do
      assert {year.shortest.seconds, year.longest.seconds} == year.tracks |> Enum.map(& &1.seconds) |> Enum.min_max()
    end
  end

  describe "the filters of a track" do
    test "a main artist with fewer than 50,000 followers", %{year: year, picks: picks} do
      assert filtered(year, :smaller) == picked(picks, &match?([%{"followers" => count} | _] when count < 50_000, &1))
    end

    test "an artist picked on at least three Fridays", %{year: year, picks: picks, fridays: fridays} do
      assert filtered(year, :regular) == picked(picks, fn artists -> Enum.any?(artists, &(fridays[&1["name"]] >= 3)) end)
    end

    test "several artists, channels and labels left out", %{year: year, picks: picks} do
      assert filtered(year, :collab) == picked(picks, &match?([_, _ | _], &1))
    end

    test "the country of the main artist", %{year: year, picks: picks} do
      for {filter, country} <- [us: "US", fr: "FR", gb: "GB", kr: "KR"] do
        assert [_ | _] = tracks = filtered(year, filter)
        assert tracks == picked(picks, &match?([%{"country" => ^country} | _], &1))
      end
    end
  end
end
