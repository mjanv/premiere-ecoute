defmodule PremiereEcoute.Wrapped.StreamerYearTest do
  use PremiereEcoute.DataCase, async: true

  import PremiereEcoute.Wrapped.WrappedFixtures

  alias PremiereEcoute.Discography.Album.Track
  alias PremiereEcoute.Discography.Single
  alias PremiereEcoute.Discography.SingleFixtures
  alias PremiereEcoute.Wrapped.StreamerYear

  @year Date.utc_today().year

  # Four viewers besides viewer1 voting 8 on every track: five voters per track
  @others for n <- 2..5, do: {"viewer#{n}", "8"}

  # Album `n` with `count` tracks
  defp album_of(n, count) do
    tracks =
      for i <- 1..count,
          do: %Track{provider_ids: %{spotify: "track#{n}-#{i}"}, name: "Track #{i}", track_number: i, duration_ms: 180_000}

    # The album's tracks come back in no set order: votes go to them in their order on the album
    album = album_record(n, %{tracks: tracks})
    %{album | tracks: Enum.sort_by(album.tracks, & &1.track_number)}
  end

  defp runs(year),
    do: Enum.map(year.runs, &{&1.session.name, Enum.map(&1.tracks, fn track -> track.number end), Float.round(&1.average, 2)})

  setup do
    {:ok, streamer: user_fixture(%{role: :streamer})}
  end

  describe "promoted/2" do
    # An admin opens it without the flag, whose cache is shared by the tests running at once
    setup do
      {:ok, streamer: user_fixture(%{role: :admin})}
    end

    test "gives the year of the running campaign", %{streamer: streamer} do
      listened(streamer, 1, ["8"])

      assert StreamerYear.promoted(streamer, Date.new!(@year, 12, 20)) == @year
      assert StreamerYear.promoted(streamer, Date.new!(@year, 12, 1)) == nil
    end

    test "gives nothing without a session during the year", %{streamer: streamer} do
      assert StreamerYear.promoted(streamer, Date.new!(@year, 12, 20)) == nil
    end
  end

  describe "build/2" do
    test "counts the sessions, the albums, the singles and the chat's votes of the year", %{streamer: streamer} do
      album = listened(streamer, 1, ["8", "6"])
      listened(streamer, album, ["7"])
      listened(streamer, 2, ["4"], others: [{"viewer2", "6"}])
      listened_single(streamer, 1, "9", others: [{"viewer3", "7"}])

      year = StreamerYear.build(streamer, @year)

      assert year.streamer == streamer.username
      assert %{sessions: 4, albums: 2, singles: 1, votes: 7, voters: 3} = year.totals

      assert Enum.map(year.sessions, &{&1.kind, &1.name}) == [
               album: "Album 1",
               album: "Album 1",
               album: "Album 2",
               single: "Single 1"
             ]
    end

    test "counts an album of one track as a single", %{streamer: streamer} do
      # Apart in time: sessions of the same second come in no set order
      [first, second] = for hour <- [20, 21], do: DateTime.new!(Date.new!(@year, 1, 1), Time.new!(hour, 0, 0))
      listened(streamer, album_of(1, 1), ["8"], others: [{"viewer2", "6"}], voted_at: first)
      listened_single(streamer, 1, "9", others: [{"viewer3", "7"}], voted_at: second)

      year = StreamerYear.build(streamer, @year)

      assert %{sessions: 2, albums: 0, singles: 2} = year.totals
      assert Enum.map(year.sessions, &{&1.kind, &1.name}) == [single: "Track 1", single: "Single 1"]
      assert Enum.all?(year.months, &(&1.albums == []))
      assert year.runs == []
      assert length(year.singles) == 2
    end

    test "leaves out the sessions of another streamer and of another year", %{streamer: streamer} do
      listened(user_fixture(%{role: :streamer}), 1, ["8"])
      listened(streamer, 2, ["8"], voted_at: DateTime.new!(Date.new!(@year - 1, 6, 1), ~T[20:00:00]))

      assert %{totals: %{sessions: 0, votes: 0}, sessions: [], attendance: [], albums: [], singles: []} =
               StreamerYear.build(streamer, @year)
    end

    test "puts each album in the month its session started, with the chat's favourite", %{streamer: streamer} do
      listened(streamer, 1, ["5"])
      listened(streamer, 2, ["9"])
      listened_single(streamer, 1, "10")

      months = StreamerYear.build(streamer, @year).months
      month = Enum.at(months, Date.utc_today().month - 1)

      assert length(months) == 12
      assert [_, _] = month.albums
      assert %{name: "Album 2", chat: 9.0} = month.best
    end

    test "ranks the albums and the singles the chat scored best, each once", %{streamer: streamer} do
      album = listened(streamer, 1, ["5"])
      listened(streamer, album, ["6"])
      listened(streamer, 2, ["9"])
      listened(streamer, 3, ["7"], vote_options: ["smash", "pass"])
      listened_single(streamer, 1, "4")
      listened_single(streamer, 2, "8")

      year = StreamerYear.build(streamer, @year)

      assert [%{name: "Album 2", chat: 9.0}, %{name: "Album 1", chat: 6.0}] = year.albums
      assert [%{name: "Single 2", chat: 8.0}, %{name: "Single 1", chat: 4.0}] = year.singles
    end

    test "gives no chat score to a session only the streamer voted in", %{streamer: streamer} do
      listened(streamer, 1, ["9"], is_streamer: true)

      assert %{albums: [], attendance: [], sessions: [session]} = StreamerYear.build(streamer, @year)
      assert %{chat: nil, streamer: 9.0, voters: 0} = session
    end

    test "ranks the chat's best runs, each album once with its best session", %{streamer: streamer} do
      album = listened(streamer, album_of(1, 5), ~w(2 10 10 10 4), others: @others)
      listened(streamer, album, ~w(0 0 0 0 0), others: @others)
      listened(streamer, album_of(2, 3), ~w(6 6 6), others: @others)

      # Per track, (viewer1 + 4 * 8) / 5: 6.8, 8.4, 8.4, 8.4, 7.2 on Album 1, 7.6 on Album 2
      assert runs(StreamerYear.build(streamer, @year)) == [{"Album 1", [2, 3, 4], 8.4}, {"Album 2", [1, 2, 3], 7.6}]
    end

    test "brings the run scores to /10", %{streamer: streamer} do
      listened(streamer, album_of(1, 3), ~w(5 5 5),
        others: for(n <- 2..5, do: {"viewer#{n}", "5"}),
        vote_options: ~w(0 1 2 3 4 5)
      )

      assert runs(StreamerYear.build(streamer, @year)) == [{"Album 1", [1, 2, 3], 10.0}]
    end

    test "needs five chat voters on each track of a run, the streamer left out", %{streamer: streamer} do
      listened(streamer, album_of(1, 3), ~w(9 9 9), others: Enum.take(@others, 3))
      listened(streamer, album_of(2, 3), ~w(9 9 9), others: Enum.take(@others, 4), is_streamer: true)
      listened(streamer, album_of(3, 3), ~w(9 9 9), others: Enum.take(@others, 4), vote_options: ["smash", "pass"])

      assert StreamerYear.build(streamer, @year).runs == []
    end

    test "gives no streamer score to a session the streamer did not vote in", %{streamer: streamer} do
      listened(streamer, 1, ["6"])

      assert %{sessions: [%{chat: 6.0, streamer: nil}]} = StreamerYear.build(streamer, @year)
    end

    test "finds the album the chat and the streamer scored furthest apart, and the closest of the others", %{
      streamer: streamer
    } do
      # {album, streamer, chat}
      for {n, own, chat} <- [{1, "9", "2"}, {2, "8", "4"}, {3, "3", "8"}, {4, "6", "6"}, {5, "7", "6"}],
          do: listened(streamer, n, [own], others: [{"viewer2", chat}], is_streamer: true)

      # Left out: the streamer did not vote
      listened(streamer, 6, ["1"])

      assert %{apart: apart, together: %{name: "Album 4", chat: 6.0, streamer: 6.0}} =
               StreamerYear.build(streamer, @year).versus

      assert Enum.map(apart, & &1.name) == ["Album 1"]
    end

    test "finds no album agreed on when only one has both scores", %{streamer: streamer} do
      listened(streamer, 1, ["9"], others: [{"viewer2", "2"}], is_streamer: true)

      assert %{apart: [%{name: "Album 1"}], together: nil} = StreamerYear.build(streamer, @year).versus
    end

    test "takes as track of the year the best one among those five viewers voted on", %{streamer: streamer} do
      listened(streamer, album_of(1, 3), ~w(6 10 4), others: @others)
      listened(streamer, album_of(2, 3), ~w(10))
      listened_single(streamer, 1, "10")

      # (10 + 4 * 8) / 5
      assert %{number: 2, name: "Track 2", score: 8.4, session: %{name: "Album 1"}} =
               StreamerYear.build(streamer, @year).top_track
    end

    test "takes the best track of any album when none has five voters", %{streamer: streamer} do
      listened(streamer, 1, ["6", "9"])

      assert %{number: 2, score: 9.0} = StreamerYear.build(streamer, @year).top_track
    end

    test "has no track of the year without an album", %{streamer: streamer} do
      listened_single(streamer, 1, "10")

      assert StreamerYear.build(streamer, @year).top_track == nil
    end

    test "keeps a release of another year in the calendar, out of every ranking", %{streamer: streamer} do
      old = %{release_date: Date.new!(@year - 1, 12, 31)}
      listened(streamer, album_record(1, old), ~w(9 9 9), others: @others, is_streamer: true)

      {:ok, single} =
        %{provider_ids: %{spotify: "old-single"}, name: "Old Single"}
        |> Map.merge(old)
        |> SingleFixtures.single_fixture()
        |> Single.create_if_not_exists()

      listened_single(streamer, single, "9")

      year = StreamerYear.build(streamer, @year)

      assert %{sessions: 2, albums: 1, singles: 1} = year.totals
      assert [%{name: "Album 1"}] = Enum.at(year.months, Date.utc_today().month - 1).albums
      assert %{attendance: [], albums: [], singles: [], runs: [], versus: %{apart: []}, top_track: nil} = year
    end

    test "finds the three sessions with the most voters, albums and singles alike", %{streamer: streamer} do
      listened(streamer, 1, ["6"])
      listened(streamer, 2, ["7"], others: [{"viewer2", "8"}, {"viewer3", "8"}])
      listened_single(streamer, 1, "5", others: [{"viewer2", "8"}])
      listened(streamer, 3, ["7"], is_streamer: true)

      assert [%{name: "Album 2", voters: 3}, %{name: "Single 1", voters: 2}, %{name: "Album 1", voters: 1}] =
               StreamerYear.build(streamer, @year).attendance
    end
  end
end
