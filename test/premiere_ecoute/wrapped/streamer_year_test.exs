defmodule PremiereEcoute.Wrapped.StreamerYearTest do
  use PremiereEcoute.DataCase, async: true

  import PremiereEcoute.Wrapped.WrappedFixtures

  alias PremiereEcoute.Wrapped.StreamerYear

  @year Date.utc_today().year

  setup do
    {:ok, streamer: user_fixture(%{role: :streamer})}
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

    test "gives no streamer score to a session the streamer did not vote in", %{streamer: streamer} do
      listened(streamer, 1, ["6"])

      assert %{sessions: [%{chat: 6.0, streamer: nil}]} = StreamerYear.build(streamer, @year)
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
