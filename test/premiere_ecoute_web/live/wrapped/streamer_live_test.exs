defmodule PremiereEcouteWeb.Wrapped.StreamerLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import PremiereEcoute.Wrapped.WrappedFixtures

  alias PremiereEcoute.Events.Store
  alias PremiereEcoute.Events.WrappedCardSeen
  alias PremiereEcouteCore.FeatureFlag

  @year Date.utc_today().year

  setup do
    streamer = user_fixture(%{role: :streamer})
    listened(streamer, 1, ["8"], others: [{"viewer2", "6"}])
    listened_single(streamer, 1, "9")

    tester = user_fixture(%{role: :viewer})
    FeatureFlag.enable(:streamer_wrapped, for_actor: tester)

    {:ok, streamer: streamer, tester: tester}
  end

  defp year_path(streamer, year \\ @year), do: ~p"/wrapped/#{year}/streamers/#{streamer.username}"

  defp cards(view) do
    [data] = view |> element("#wrapped-streamer") |> render() |> Floki.parse_fragment!() |> Floki.attribute("data-cards")
    Jason.decode!(data)
  end

  test "shows a tester the cards of a streamer's year", %{conn: conn, streamer: streamer, tester: tester} do
    {:ok, view, _html} = conn |> log_in_user(tester) |> live(year_path(streamer))
    cards = cards(view)

    assert Enum.map(cards, & &1["type"]) == ~w(waiting hero month attendance album track single wall finale)
    assert %{"streamer" => name, "figures" => [_, _, _, _]} = Enum.at(cards, 1)
    assert name == streamer.username
    assert %{"session" => %{"name" => "Album 1", "score" => 7.0, "single" => false}} = Enum.find(cards, &(&1["type"] == "album"))
    assert %{"covers" => [_]} = Enum.find(cards, &(&1["type"] == "wall"))
  end

  test "closes on the figures of the whole site and the way to the viewer's own Wrapped", %{
    conn: conn,
    streamer: streamer,
    tester: tester
  } do
    {:ok, view, _html} = conn |> log_in_user(tester) |> live(year_path(streamer))

    assert %{"type" => "finale", "lines" => lines, "url" => url} = view |> cards() |> List.last()
    assert %{"albums" => "1 album", "collections" => "0 playlists"} = lines
    assert lines["year"] == "#{@year} was a blast"
    assert url =~ ~p"/wrapped/#{@year}"
  end

  test "records the cards that come up, without the waiting one", %{conn: conn, streamer: streamer, tester: tester} do
    {:ok, view, _html} = conn |> log_in_user(tester) |> live(year_path(streamer))
    play = Ecto.UUID.generate()

    for index <- [0, 1, 8, 9], do: render_hook(view, "card", %{play: play, index: index})

    assert [%WrappedCardSeen{card: "hero", position: 1} = first, %WrappedCardSeen{card: "finale", position: 8, total: 8}] =
             Store.read("wrapped_play-#{tester.id}")

    assert %{play: ^play, kind: "streamer", year: @year} = first
    assert first.streamer_id == streamer.id
  end

  test "does not tell how many viewers came to a session", %{conn: conn, streamer: streamer, tester: tester} do
    {:ok, view, _html} = conn |> log_in_user(tester) |> live(year_path(streamer))

    assert %{"sessions" => [session, _]} = view |> cards() |> Enum.find(&(&1["type"] == "attendance"))
    refute Map.has_key?(session, "voters")
  end

  test "lets an admin open the year of any streamer", %{conn: conn, streamer: streamer} do
    admin = user_fixture(%{role: :admin})

    assert {:ok, _view, _html} = conn |> log_in_user(admin) |> live(year_path(streamer))
  end

  test "sends anyone else away", %{conn: conn, streamer: streamer} do
    assert {:error, {:live_redirect, %{to: "/"}}} = live(conn, year_path(streamer))

    other = user_fixture(%{role: :streamer})
    assert {:error, {:live_redirect, %{to: "/"}}} = conn |> log_in_user(other) |> live(year_path(streamer))
  end

  test "sends away a streamer who is not a tester, even from their own year", %{conn: conn, streamer: streamer} do
    assert {:error, {:live_redirect, %{to: "/"}}} = conn |> log_in_user(streamer) |> live(year_path(streamer))
  end

  test "sends away from an unknown streamer or a year without Wrapped", %{conn: conn, streamer: streamer, tester: tester} do
    conn = log_in_user(conn, tester)

    assert {:error, {:live_redirect, %{to: "/"}}} = live(conn, ~p"/wrapped/#{@year}/streamers/nobody")
    assert {:error, {:live_redirect, %{to: "/"}}} = live(conn, year_path(streamer, 2020))
  end

  test "shows a year without session as its first card only", %{conn: conn, tester: tester} do
    streamer = user_fixture(%{role: :streamer})
    {:ok, view, _html} = conn |> log_in_user(tester) |> live(year_path(streamer))

    assert [%{"type" => "waiting"}, %{"type" => "hero"}, %{"type" => "finale"}] = cards(view)
  end
end
