defmodule PremiereEcouteWeb.Sessions.SessionSelectionLiveTest do
  use PremiereEcouteWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Hammox
  import PremiereEcoute.Discography.SingleFixtures

  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Apis.Video.YoutubeApi
  alias PremiereEcoute.Discography.Album.Track
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Youtube.Video

  setup :verify_on_exit!

  setup do
    user = user_fixture(%{role: :streamer, spotify: %{user_id: "spotify_user_123", username: "spotifyuser"}})
    {:ok, user: user}
  end

  describe "Twitch markers option" do
    setup do
      FunWithFlags.enable(:listening_session_free)
      on_exit(fn -> FunWithFlags.disable(:listening_session_free) end)
      :ok
    end

    test "is off by default and carried to the prepared session once toggled", %{conn: conn, user: user} do
      conn = log_in_user(conn, user)
      {:ok, view, _html} = live(conn, ~p"/sessions/new")

      view |> element("button[phx-value-source='free']") |> render_click()
      view |> render_hook("update_free_session_name", %{"name" => "Crate digging"})

      view
      |> element("form[phx-change='vote_options_preset_change']")
      |> render_change(%{"preset" => "0-10"})

      view |> element("[phx-click='select_free_vote_mode'][phx-value-mode='chat']") |> render_click()
      view |> element("[phx-click='toggle_twitch_markers']") |> render_click()

      {:error, {:live_redirect, %{to: "/sessions/" <> rest}}} =
        view |> element("[phx-click='prepare_session']") |> render_click()

      [share_token, "dashboard"] = String.split(rest, "/")
      assert ListeningSession.option(ListeningSession.get_by_share_token(share_token), "twitch_markers") == true
    end
  end

  describe "clip source button" do
    test "is disabled when the listening_session_clip flag is off", %{conn: conn, user: user} do
      conn = log_in_user(conn, user)
      {:ok, view, _html} = live(conn, ~p"/sessions/new")

      assert has_element?(view, "button[disabled][phx-value-source='clip']")
    end

    test "is enabled and selectable when the listening_session_clip flag is on", %{conn: conn, user: user} do
      FunWithFlags.enable(:listening_session_clip)
      on_exit(fn -> FunWithFlags.disable(:listening_session_clip) end)

      conn = log_in_user(conn, user)
      {:ok, view, _html} = live(conn, ~p"/sessions/new")

      refute has_element?(view, "button[disabled][phx-value-source='clip']")

      view |> element("button[phx-value-source='clip']") |> render_click()

      assert has_element?(view, "#step-2")
    end
  end

  describe "interlude skip preview" do
    setup %{conn: conn, user: user} do
      FunWithFlags.enable(:listening_session_album)
      on_exit(fn -> FunWithFlags.disable(:listening_session_album) end)

      album =
        album_fixture(%{
          tracks: [
            %Track{provider_ids: %{spotify: "intro"}, name: "Intro", track_number: 1, duration_ms: 20_000},
            %Track{provider_ids: %{spotify: "skit"}, name: "Skit", track_number: 2, duration_ms: 30_000},
            %Track{provider_ids: %{spotify: "edge"}, name: "Edge", track_number: 3, duration_ms: 45_000},
            %Track{provider_ids: %{spotify: "song"}, name: "Song", track_number: 4, duration_ms: 200_000}
          ]
        })

      expect(SpotifyApi.Mock, :get_album, fn "album123" -> {:ok, album} end)

      {:ok, view, _html} = live(log_in_user(conn, user), ~p"/sessions/new")
      view |> element("button[phx-value-source='album']") |> render_click()
      render_click(view, "select_album", %{"album_id" => "album123"})
      render_async(view)

      {:ok, view: view}
    end

    test "counts and badges tracks strictly shorter than the default 45s threshold", %{view: view} do
      refute has_element?(view, "#interlude-form p.invisible")
      assert view |> element("#interlude-form") |> render() =~ "2 tracks will not be voted on"
      assert no_vote_badges(view) == 2
    end

    test "updates the preview when the threshold changes", %{view: view} do
      view |> element("#interlude-form") |> render_change(%{"enabled" => "on", "threshold" => "25"})

      assert view |> element("#interlude-form") |> render() =~ "1 track will not be voted on"
      assert no_vote_badges(view) == 1
    end

    test "hides the count and the badges when interlude skip is off", %{view: view} do
      # An unchecked checkbox is absent from the params, which form/render_change cannot express.
      render_change(view, "set_interlude", %{"threshold" => "45"})

      # The line stays in the DOM, invisible, so the box keeps its height.
      assert has_element?(view, "#interlude-form p.invisible", "will not be voted on")
      assert no_vote_badges(view) == 0
    end
  end

  defp no_vote_badges(view), do: length(Regex.scan(~r/>\s*no vote\s*</, render(view)))

  describe "clip wizard flow" do
    setup do
      FunWithFlags.enable(:listening_session_clip)
      on_exit(fn -> FunWithFlags.disable(:listening_session_clip) end)
      :ok
    end

    test "search, select, and prepare a clip session", %{conn: conn, user: user} do
      expect(YoutubeApi.Mock, :search_track_videos, fn "one more time" ->
        {:ok,
         [
           %Video{
             id: "yt_abc123",
             url: "https://www.youtube.com/watch?v=yt_abc123",
             title: "One More Time (Official Video)",
             channel_title: "Sample Artist",
             published_at: "2020-01-01T00:00:00Z",
             thumbnail_url: "https://i.ytimg.com/vi/yt_abc123/hqdefault.jpg"
           }
         ]}
      end)

      expect(YoutubeApi.Mock, :get_video, 2, fn "yt_abc123" ->
        {:ok,
         %Video{
           id: "yt_abc123",
           title: "One More Time (Official Video)",
           channel_title: "Sample Artist",
           duration: "PT3M20S",
           thumbnail_url: "https://i.ytimg.com/vi/yt_abc123/maxresdefault.jpg"
         }}
      end)

      single = single_fixture(%{name: "One More Time"})
      expect(SpotifyApi.Mock, :search_singles, fn _query -> {:ok, [single]} end)

      conn = log_in_user(conn, user)
      {:ok, view, _html} = live(conn, ~p"/sessions/new")

      view |> element("button[phx-value-source='clip']") |> render_click()

      view
      |> form("#clip-search-form", %{"query" => "one more time"})
      |> render_change()

      render_async(view)

      view |> element("[phx-click='select_clip_video'][phx-value-video_id='yt_abc123']") |> render_click()

      render_async(view)

      assert has_element?(view, "#resolved-clip-single")

      view
      |> element("form[phx-change='vote_options_preset_change']")
      |> render_change(%{"preset" => "0-10"})

      {:error, {:live_redirect, %{to: to}}} =
        view |> element("[phx-click='prepare_session']") |> render_click()

      assert to =~ "/dashboard"
    end

    test "shows an error flash when the YouTube search fails", %{conn: conn, user: user} do
      expect(YoutubeApi.Mock, :search_track_videos, fn "broken query" -> {:error, :timeout} end)

      conn = log_in_user(conn, user)
      {:ok, view, _html} = live(conn, ~p"/sessions/new")

      view |> element("button[phx-value-source='clip']") |> render_click()

      view
      |> form("#clip-search-form", %{"query" => "broken query"})
      |> render_change()

      html = render_async(view)

      assert html =~ "Video search failed"
    end

    test "clicking a stale search result (no longer in the current results) is a no-op", %{conn: conn, user: user} do
      expect(YoutubeApi.Mock, :search_track_videos, fn "one more time" ->
        {:ok,
         [
           %Video{
             id: "yt_abc123",
             url: "https://www.youtube.com/watch?v=yt_abc123",
             title: "One More Time (Official Video)",
             channel_title: "Sample Artist",
             published_at: "2020-01-01T00:00:00Z",
             thumbnail_url: "https://i.ytimg.com/vi/yt_abc123/hqdefault.jpg"
           },
           %Video{
             id: "yt_def456",
             url: "https://www.youtube.com/watch?v=yt_def456",
             title: "One More Time (Live)",
             channel_title: "Sample Artist Live",
             published_at: "2020-01-01T00:00:00Z",
             thumbnail_url: "https://i.ytimg.com/vi/yt_def456/hqdefault.jpg"
           }
         ]}
      end)

      conn = log_in_user(conn, user)
      {:ok, view, _html} = live(conn, ~p"/sessions/new")

      view |> element("button[phx-value-source='clip']") |> render_click()

      view
      |> form("#clip-search-form", %{"query" => "one more time"})
      |> render_change()

      render_async(view)

      render_click(view, "select_clip_video", %{"video_id" => "yt_stale_id_not_in_results"})

      refute has_element?(view, "[phx-click='prepare_session']")
      refute has_element?(view, "#selected-clip-video")
    end

    test "selecting a video id with an empty result list (no search performed yet) is a no-op", %{conn: conn, user: user} do
      conn = log_in_user(conn, user)
      {:ok, view, _html} = live(conn, ~p"/sessions/new")

      view |> element("button[phx-value-source='clip']") |> render_click()

      html = render_click(view, "select_clip_video", %{"video_id" => "yt_abc123"})

      refute has_element?(view, "[phx-click='prepare_session']")
      refute has_element?(view, "#selected-clip-video")
      assert html =~ "Search YouTube videos"
    end

    test "selecting a video while a search is still in flight is a no-op", %{conn: conn, user: user} do
      test_pid = self()

      stub(YoutubeApi.Mock, :search_track_videos, fn "one more time" ->
        send(test_pid, :search_started)
        Process.sleep(200)
        {:ok, []}
      end)

      conn = log_in_user(conn, user)
      {:ok, view, _html} = live(conn, ~p"/sessions/new")

      view |> element("button[phx-value-source='clip']") |> render_click()

      view
      |> form("#clip-search-form", %{"query" => "one more time"})
      |> render_change()

      assert_receive :search_started, 1000

      html = render_click(view, "select_clip_video", %{"video_id" => "yt_abc123"})

      refute has_element?(view, "[phx-click='prepare_session']")
      assert html =~ "Searching videos"
      refute has_element?(view, "#selected-clip-video")
    end
  end
end
