defmodule PremiereEcouteWeb.Wrapped.StreamerLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import PremiereEcoute.Wrapped.WrappedFixtures

  alias PremiereEcoute.Apis.MusicProvider.DeezerApi.Mock, as: DeezerApi
  alias PremiereEcoute.Apis.Streaming.TwitchApi.Mock, as: TwitchApi
  alias PremiereEcoute.Events.Store
  alias PremiereEcoute.Events.WrappedCardSeen
  alias PremiereEcoute.Wrapped.Recap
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

  test "plays a classic from the waiting card, to test the sound", %{conn: conn, streamer: streamer, tester: tester} do
    # As the real one, which only takes the ID as a string
    stub(DeezerApi, :get_track_preview, fn id when is_binary(id) -> {:ok, "https://preview/#{id}"} end)

    {:ok, view, _html} = conn |> log_in_user(tester) |> live(year_path(streamer))

    [key] =
      view |> element("[data-waiting] [data-listen]") |> render() |> Floki.parse_fragment!() |> Floki.attribute("data-listen")

    render_hook(view, "listen", %{"key" => key})

    assert_reply view, %{tracks: [%{name: "One More Time", artist: "Daft Punk", url: "https://preview/3135553"}]}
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

  test "is linked from the home page of a streamer who can open it, while it is promoted", %{conn: conn, streamer: streamer} do
    conn = log_in_user(conn, streamer)
    link = ~s|a#wrapped-streamer-banner[href="#{year_path(streamer)}"]|

    {:ok, home, _html} = live(conn, ~p"/home")
    refute has_element?(home, link)

    FeatureFlag.enable(:streamer_wrapped, for_actor: streamer)

    {:ok, home, _html} = live(conn, ~p"/home")
    # From December 14th only: the sessions are of the current year
    assert has_element?(home, link) == (Recap.campaign_year() == @year)
  end

  test "sends a visitor to log in, and opens to any other user", %{conn: conn, streamer: streamer} do
    assert {:error, {:redirect, %{to: "/", flash: %{"error" => "You must log in to access this page."}}}} =
             live(conn, year_path(streamer))

    other = user_fixture(%{role: :viewer})
    assert {:ok, _view, _html} = conn |> log_in_user(other) |> live(year_path(streamer))
  end

  test "lets a streamer open their own year without the flag", %{conn: conn, streamer: streamer} do
    assert {:ok, _view, _html} = conn |> log_in_user(streamer) |> live(year_path(streamer))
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

  describe "the Music Friday" do
    @friday_cards ~w(friday friday_year friday_regulars friday_little_known friday_extremes friday_wall)

    setup %{conn: conn, tester: tester} do
      streamer = user_fixture(%{role: :streamer, twitch: %{user_id: "468884133"}})
      stub(TwitchApi, :get_user, fn _id -> {:error, :unavailable} end)

      {:ok, conn: log_in_user(conn, tester), streamer: streamer}
    end

    test "comes just before the last card, for its streamer", %{conn: conn, streamer: streamer} do
      {:ok, view, _html} = live(conn, year_path(streamer, 2026))
      types = view |> cards() |> Enum.map(& &1["type"])

      assert types == ["waiting", "hero"] ++ @friday_cards ++ ["finale"]
      assert has_element?(view, "#wrapped-streamer[data-friday]")
    end

    test "is not shown for another streamer", %{conn: conn} do
      other = user_fixture(%{role: :streamer, twitch: %{user_id: "1"}})
      {:ok, view, _html} = live(conn, year_path(other, 2026))

      refute Enum.any?(cards(view), &(&1["type"] in @friday_cards))
      refute has_element?(view, "#wrapped-streamer[data-friday]")
    end

    test "plays every track of a little known artist, in the order of the year", %{conn: conn, streamer: streamer} do
      stub(DeezerApi, :get_track_preview, fn id -> {:ok, "https://preview/#{id}"} end)

      {:ok, view, _html} = live(conn, year_path(streamer, 2026))

      %{"artists" => [%{"play" => key, "picks" => picks} | _]} =
        view |> cards() |> Enum.find(&(&1["type"] == "friday_little_known"))

      tracks = PremiereEcoute.Wrapped.music_friday(streamer, 2026).tracks
      expected = for index <- picks, track = Enum.at(tracks, index), do: {track.name, "https://preview/#{track.deezer}"}

      render_hook(view, "listen", %{"key" => key})

      assert_reply view, %{tracks: played}
      assert [_, _ | _] = expected
      assert Enum.map(played, &{&1.name, &1.url}) == expected
    end

    test "plays the track of a cover", %{conn: conn, streamer: streamer} do
      stub(DeezerApi, :get_track_preview, fn id -> {:ok, "https://preview/#{id}"} end)
      [%{name: name, deezer: id} | _] = PremiereEcoute.Wrapped.music_friday(streamer, 2026).tracks
      url = "https://preview/#{id}"

      {:ok, view, _html} = live(conn, year_path(streamer, 2026))
      render_hook(view, "listen", %{"key" => "friday-0"})

      assert_reply view, %{tracks: [%{name: ^name, url: ^url}]}
    end
  end
end
