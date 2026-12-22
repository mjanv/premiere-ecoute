defmodule PremiereEcoute.Wrapped.UsageTest do
  use PremiereEcoute.DataCase, async: true

  import PremiereEcoute.Wrapped.WrappedFixtures

  alias PremiereEcoute.Wrapped.Services.TrackUsage
  alias PremiereEcoute.Wrapped.Usage

  @cards ~w(year_in_music top_album recap)

  # Events outlive their test: each one reads a year of its own
  setup do
    {:ok, year: Enum.random(10_000..1_000_000_000)}
  end

  # Plays the cards at these places
  defp play(user, year, indexes, attrs \\ %{}) do
    play = Ecto.UUID.generate()
    for i <- indexes, do: TrackUsage.card_seen(user, play, i, @cards, Map.merge(%{kind: :viewer, year: year}, attrs))
    play
  end

  test "is empty for a year nobody played", %{year: year} do
    none = %{plays: 0, people: 0, followed: 0, finished: 0}

    assert Usage.of_year(year) == %{viewer: none, streamer: none, shares: 0, cards: [], plays: []}
  end

  test "counts the openings and the shares of the viewers", %{year: year} do
    [one, two] = for _ <- 1..2, do: recap_fixture(user_fixture(), year)
    for recap <- [one, one, two], do: TrackUsage.viewed(recap)
    TrackUsage.shared(one)

    assert %{viewer: %{plays: 3, people: 2, followed: 0}, shares: 1} = Usage.of_year(year)
  end

  test "tells the plays that reached the last card, apart for viewers and streamers", %{year: year} do
    [user, streamer] = for _ <- 1..2, do: user_fixture()
    play(user, year, [0, 1, 2])
    play(user, year, [0])
    play(user, year, [0, 1], %{kind: :streamer, streamer_id: streamer.id})
    play(user, year, [0, 1, 2], %{year: year + 1})

    assert %{viewer: viewer, streamer: streamer} = Usage.of_year(year)
    assert %{followed: 2, finished: 1} = viewer
    assert streamer == %{plays: 1, people: 1, followed: 1, finished: 0}
  end

  test "counts a card once per play, in the order of the Wrapped", %{year: year} do
    user = user_fixture()
    play(user, year, [0, 1, 0, 1, 2])
    play(user, year, [0, 1])

    assert [first, second, last] = Usage.of_year(year).cards
    assert %{kind: "viewer", card: "year_in_music", plays: 2} = first
    assert %{card: "top_album", plays: 2} = second
    # Nothing follows the last card: its time is unknown
    assert %{card: "recap", plays: 1, seconds: nil} = last
    assert first.seconds >= 0
  end

  test "lists the plays, the latest first, with the furthest card reached", %{year: year} do
    [user, streamer] = for _ <- 1..2, do: user_fixture()
    older = play(user, year, [0, 1, 0])
    newer = play(user, year, [0], %{kind: :streamer, streamer_id: streamer.id})

    assert [%{play: ^newer} = latest, %{play: ^older} = first] = Usage.of_year(year).plays
    assert {latest.username, latest.streamer} == {user.username, streamer.username}
    assert %{kind: "viewer", streamer: nil, last_card: "top_album", position: 2, total: 3} = first
  end
end
