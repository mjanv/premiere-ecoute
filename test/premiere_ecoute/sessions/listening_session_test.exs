defmodule PremiereEcoute.Sessions.ListeningSessionTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Album.Track
  alias PremiereEcoute.Discography.Playlist
  alias PremiereEcoute.Discography.Single
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.ListeningSession.TrackMarker

  setup do
    user = user_fixture(%{role: :streamer})
    viewer = user_fixture(%{role: :viewer})
    {:ok, album} = Album.create(album_fixture())
    {:ok, playlist} = Playlist.create(playlist_fixture(%{title: "Playlist", tracks: []}))

    {:ok, %{user: user, viewer: viewer, album: album, playlist: playlist}}
  end

  describe "create/1" do
    test "can create a new listening session for an existing user and album", %{
      user: user,
      album: album
    } do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})

      assert %PremiereEcoute.Sessions.ListeningSession{
               status: :preparing,
               source: :album,
               vote_options: ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10"],
               started_at: nil,
               ended_at: nil,
               current_track: nil,
               album: album
             } = session

      assert %Album{
               provider_ids: %{spotify: "album123"},
               name: "Sample Album",
               artist: %PremiereEcoute.Discography.Artist{name: "Sample Artist"},
               release_date: ~D[2023-01-01],
               cover_url: "http://example.com/cover.jpg",
               total_tracks: 2,
               tracks: [
                 %Track{
                   provider_ids: %{spotify: "track001"},
                   name: "Track One",
                   track_number: 1,
                   duration_ms: 210_000
                 },
                 %Track{
                   provider_ids: %{spotify: "track002"},
                   name: "Track Two",
                   track_number: 2,
                   duration_ms: 180_000
                 }
               ]
             } = album
    end

    test "can create a new listening session with different voting options", %{
      user: user,
      album: album
    } do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id, vote_options: ["smash", "pass"]})

      assert %PremiereEcoute.Sessions.ListeningSession{
               status: :preparing,
               source: :album,
               vote_options: ["smash", "pass"],
               started_at: nil,
               ended_at: nil,
               current_track: nil,
               album: _
             } = session
    end

    test "can create a new listening session for an existing playlist", %{
      user: user,
      playlist: playlist
    } do
      {:ok, session} = ListeningSession.create(%{source: :playlist, user_id: user.id, playlist_id: playlist.id})

      assert %PremiereEcoute.Sessions.ListeningSession{
               status: :preparing,
               source: :playlist,
               vote_options: ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10"],
               started_at: nil,
               ended_at: nil,
               current_track: nil,
               playlist: playlist
             } = session

      assert %Playlist{title: "Playlist", tracks: []} = playlist
    end
  end

  describe "get/1" do
    test "can get an existing listening session", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})

      session = ListeningSession.get(session.id)

      assert %PremiereEcoute.Sessions.ListeningSession{
               status: :preparing,
               started_at: nil,
               album: album,
               ended_at: nil
             } = session

      assert %Album{
               provider_ids: %{spotify: "album123"},
               name: "Sample Album",
               artist: %PremiereEcoute.Discography.Artist{name: "Sample Artist"},
               release_date: ~D[2023-01-01],
               cover_url: "http://example.com/cover.jpg",
               total_tracks: 2,
               tracks: [
                 %Track{
                   provider_ids: %{spotify: "track001"},
                   name: "Track One",
                   track_number: 1,
                   duration_ms: 210_000
                 },
                 %Track{
                   provider_ids: %{spotify: "track002"},
                   name: "Track Two",
                   track_number: 2,
                   duration_ms: 180_000
                 }
               ]
             } = album
    end
  end

  describe "all/0" do
    test "can get all existing listening sessions", %{user: user, album: album} do
      {:ok, _} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, _} = ListeningSession.create(%{user_id: user.id, album_id: album.id})

      sessions = ListeningSession.all(where: [user_id: user.id])

      for session <- sessions do
        assert %PremiereEcoute.Sessions.ListeningSession{
                 status: :preparing,
                 source: :album,
                 started_at: nil,
                 album: album,
                 ended_at: nil
               } = session

        assert %Album{
                 provider_ids: %{spotify: "album123"},
                 name: "Sample Album",
                 artist: %PremiereEcoute.Discography.Artist{name: "Sample Artist"},
                 release_date: ~D[2023-01-01],
                 cover_url: "http://example.com/cover.jpg",
                 total_tracks: 2,
                 tracks: [
                   %Track{
                     provider_ids: %{spotify: "track001"},
                     name: "Track One",
                     track_number: 1,
                     duration_ms: 210_000
                   },
                   %Track{
                     provider_ids: %{spotify: "track002"},
                     name: "Track Two",
                     track_number: 2,
                     duration_ms: 180_000
                   }
                 ]
               } = album
      end
    end
  end

  describe "count_by_status/0" do
    test "returns empty map when no sessions exist" do
      assert ListeningSession.count_by_status() == %{}
    end

    test "counts sessions in preparing status", %{user: user, album: album} do
      {:ok, _} = ListeningSession.create(%{user_id: user.id, album_id: album.id})

      assert ListeningSession.count_by_status() == %{preparing: 1}
    end

    test "counts sessions across multiple statuses", %{user: user, album: album} do
      {:ok, s1} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, s2} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, active} = ListeningSession.start(s1)
      {:ok, _} = ListeningSession.stop(active)
      _ = s2

      assert ListeningSession.count_by_status() == %{preparing: 1, stopped: 1}
    end
  end

  describe "start/1" do
    test "can mark an existing listening to be started", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})

      {:ok, after_session} = ListeningSession.start(session)

      assert {session.status, after_session.status} == {:preparing, :active}
      assert is_nil(session.started_at)
      assert after_session.started_at.__struct__ == DateTime
    end

    test "cannot start a session when user already has an active session", %{user: user, album: album} do
      {:ok, session1} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, _active_session} = ListeningSession.start(session1)

      {:ok, session2} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:error, reason} = ListeningSession.start(session2)

      assert reason == :active_session_exists
    end

    test "can start a session after stopping the previous active session", %{user: user, album: album} do
      {:ok, session1} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, active_session} = ListeningSession.start(session1)
      {:ok, _stopped_session} = ListeningSession.stop(active_session)

      {:ok, session2} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, new_active_session} = ListeningSession.start(session2)

      assert new_active_session.status == :active
    end

    test "different users can have active sessions at the same time", %{viewer: viewer, user: user, album: album} do
      {:ok, session1} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, active_session1} = ListeningSession.start(session1)

      {:ok, session2} = ListeningSession.create(%{user_id: viewer.id, album_id: album.id})
      {:ok, active_session2} = ListeningSession.start(session2)

      assert active_session1.status == :active
      assert active_session2.status == :active
    end
  end

  describe "next_track/1 - playlist" do
    setup %{user: user, playlist: playlist} do
      track_attrs = fn name, track_id ->
        %{
          provider: :spotify,
          track_id: track_id,
          album_id: "album001",
          user_id: "spotify_user_123",
          name: name,
          artist: "Test Artist",
          duration_ms: 180_000,
          added_at: NaiveDateTime.utc_now(),
          release_date: ~D[2025-01-01]
        }
      end

      {:ok, track1} =
        %Playlist.Track{playlist_id: playlist.id}
        |> Playlist.Track.changeset(track_attrs.("Playlist Track 1", "pt001"))
        |> Repo.insert()

      {:ok, track2} =
        %Playlist.Track{playlist_id: playlist.id}
        |> Playlist.Track.changeset(track_attrs.("Playlist Track 2", "pt002"))
        |> Repo.insert()

      playlist = Playlist.get(playlist.id)
      {:ok, session} = ListeningSession.create(%{source: :playlist, user_id: user.id, playlist_id: playlist.id})
      {:ok, session} = ListeningSession.start(session)

      {:ok, %{session: session, track1: track1, track2: track2}}
    end

    test "selects the first track when no current track is set", %{session: session, track1: track1} do
      {:ok, after_session} = ListeningSession.next_track(session)

      assert after_session.current_playlist_track.id == track1.id
      assert after_session.current_playlist_track.name == "Playlist Track 1"
    end

    test "selects the second track when first is current", %{session: session, track1: track1, track2: track2} do
      {:ok, session} = ListeningSession.next_track(session)
      {:ok, after_session} = ListeningSession.next_track(session)

      assert session.current_playlist_track.id == track1.id
      assert after_session.current_playlist_track.id == track2.id
    end

    test "returns error when past the last track", %{session: session} do
      {:ok, session} = ListeningSession.next_track(session)
      {:ok, session} = ListeningSession.next_track(session)
      {:error, reason} = ListeningSession.next_track(session)

      assert reason == :no_tracks_left
    end
  end

  describe "previous_track/1 - playlist" do
    setup %{user: user, playlist: playlist} do
      track_attrs = fn name, track_id ->
        %{
          provider: :spotify,
          track_id: track_id,
          album_id: "album001",
          user_id: "spotify_user_123",
          name: name,
          artist: "Test Artist",
          duration_ms: 180_000,
          added_at: NaiveDateTime.utc_now(),
          release_date: ~D[2025-01-01]
        }
      end

      {:ok, track1} =
        %Playlist.Track{playlist_id: playlist.id}
        |> Playlist.Track.changeset(track_attrs.("Playlist Track 1", "pt001"))
        |> Repo.insert()

      {:ok, track2} =
        %Playlist.Track{playlist_id: playlist.id}
        |> Playlist.Track.changeset(track_attrs.("Playlist Track 2", "pt002"))
        |> Repo.insert()

      playlist = Playlist.get(playlist.id)
      {:ok, session} = ListeningSession.create(%{source: :playlist, user_id: user.id, playlist_id: playlist.id})
      {:ok, session} = ListeningSession.start(session)

      {:ok, %{session: session, track1: track1, track2: track2}}
    end

    test "cannot select the previous track when no current track is selected", %{session: session} do
      {:error, reason} = ListeningSession.previous_track(session)

      assert reason == :no_tracks_left
    end

    test "cannot select the previous track when the first track is selected", %{session: session} do
      {:ok, session} = ListeningSession.next_track(session)
      {:error, reason} = ListeningSession.previous_track(session)

      assert reason == :no_tracks_left
    end

    test "selects the first track when the second track is selected", %{session: session, track1: track1} do
      {:ok, session} = ListeningSession.next_track(session)
      {:ok, session} = ListeningSession.next_track(session)
      {:ok, after_session} = ListeningSession.previous_track(session)

      assert after_session.current_playlist_track.id == track1.id
    end
  end

  describe "next_track/1" do
    test "select the first track when no current track is selected", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)

      {:ok, after_session} = ListeningSession.next_track(session)

      assert is_nil(session.current_track)

      assert %PremiereEcoute.Discography.Album.Track{
               provider_ids: %{spotify: "track001"},
               name: "Track One",
               track_number: 1
             } = after_session.current_track
    end

    test "select the second track when the first track is selected", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)

      {:ok, session} = ListeningSession.next_track(session)
      {:ok, after_session} = ListeningSession.next_track(session)

      assert %PremiereEcoute.Discography.Album.Track{
               provider_ids: %{spotify: "track001"},
               name: "Track One",
               track_number: 1
             } = session.current_track

      assert %PremiereEcoute.Discography.Album.Track{
               provider_ids: %{spotify: "track002"},
               name: "Track Two",
               track_number: 2
             } = after_session.current_track
    end

    test "cannot select the next track when the last track is selected", %{
      user: user,
      album: album
    } do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)

      {:ok, session} = ListeningSession.next_track(session)
      {:ok, session} = ListeningSession.next_track(session)
      {:error, reason} = ListeningSession.next_track(session)

      assert reason == :no_tracks_left
    end
  end

  describe "previous_track/1" do
    test "cannot select the previous track when no current track is selected", %{
      user: user,
      album: album
    } do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)

      {:error, reason} = ListeningSession.previous_track(session)

      assert reason == :no_tracks_left
    end

    test "cannot select the previous track the first track is selected", %{
      user: user,
      album: album
    } do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)

      {:ok, session} = ListeningSession.next_track(session)
      {:error, reason} = ListeningSession.previous_track(session)

      assert reason == :no_tracks_left
    end

    test "cannot select the previous track when the last track is selected", %{
      user: user,
      album: album
    } do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)

      {:ok, session} = ListeningSession.next_track(session)
      {:ok, session} = ListeningSession.next_track(session)
      {:ok, after_session} = ListeningSession.previous_track(session)

      assert %PremiereEcoute.Discography.Album.Track{
               provider_ids: %{spotify: "track002"},
               name: "Track Two",
               track_number: 2
             } = session.current_track

      assert %PremiereEcoute.Discography.Album.Track{
               provider_ids: %{spotify: "track001"},
               name: "Track One",
               track_number: 1
             } = after_session.current_track
    end
  end

  describe "stop/1" do
    test "can mark a started listening session to be stopped", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)

      {:ok, after_session} = ListeningSession.stop(session)

      assert {session.status, after_session.status} == {:active, :stopped}
      assert is_nil(session.ended_at)
      assert after_session.ended_at.__struct__ == DateTime
    end

    test "cannot mark a prepared listening session to be stopped", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})

      {:error, reason} = ListeningSession.stop(session)

      assert reason == :invalid_status
    end
  end

  describe "page_for_user/3" do
    test "returns entries with preloaded associations and virtual fields applied", %{
      user: user,
      album: album
    } do
      {:ok, _} = ListeningSession.create(%{user_id: user.id, album_id: album.id})

      page = ListeningSession.page_for_user(user.id, 1)

      assert [session] = page.entries
      assert session.user.id == user.id
      assert session.user.role == :streamer
      assert session.album.id == album.id

      assert %PremiereEcoute.Discography.Artist{name: "Sample Artist"} = session.album.artist

      assert [%Track{name: "Track One", track_number: 1}, %Track{name: "Track Two", track_number: 2}] =
               Enum.sort_by(session.album.tracks, & &1.track_number)
    end
  end

  describe "page_for_user/4 filters" do
    setup %{user: user, album: album, playlist: playlist} do
      {:ok, album_session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, playlist_session} = ListeningSession.create(%{user_id: user.id, source: :playlist, playlist_id: playlist.id})
      {:ok, free_session} = ListeningSession.create(%{user_id: user.id, source: :free, name: "Friday Mix"})
      {:ok, active_session} = ListeningSession.start(album_session)

      {:ok, %{album_session: active_session, playlist_session: playlist_session, free_session: free_session}}
    end

    defp ids(page), do: page.entries |> Enum.map(& &1.id) |> Enum.sort()

    test "filters by status", %{user: user, album_session: album_session} do
      assert ids(ListeningSession.page_for_user(user.id, 1, 10, %{status: :active})) == [album_session.id]
    end

    test "filters by source", %{user: user, playlist_session: playlist_session} do
      assert ids(ListeningSession.page_for_user(user.id, 1, 10, %{source: :playlist})) == [playlist_session.id]
    end

    test "searches the album name case-insensitively", %{user: user, album: album, album_session: album_session} do
      query = album.name |> String.slice(0, 4) |> String.upcase()
      assert ids(ListeningSession.page_for_user(user.id, 1, 10, %{q: query})) == [album_session.id]
    end

    test "searches the album artist", %{user: user, album_session: album_session} do
      assert ids(ListeningSession.page_for_user(user.id, 1, 10, %{q: "sample artist"})) == [album_session.id]
    end

    test "searches the playlist title", %{user: user, playlist_session: playlist_session} do
      assert ids(ListeningSession.page_for_user(user.id, 1, 10, %{q: "Playlist"})) == [playlist_session.id]
    end

    test "searches the free session name", %{user: user, free_session: free_session} do
      assert ids(ListeningSession.page_for_user(user.id, 1, 10, %{q: "friday"})) == [free_session.id]
    end

    test "combines search and filters", %{user: user} do
      assert [] = ListeningSession.page_for_user(user.id, 1, 10, %{q: "friday", status: :active}).entries
    end

    test "treats blank filters as no filter and escapes LIKE wildcards", %{user: user} do
      assert length(ListeningSession.page_for_user(user.id, 1, 10, %{q: "  ", status: nil, source: nil}).entries) == 3
      assert [] = ListeningSession.page_for_user(user.id, 1, 10, %{q: "%"}).entries
    end

    test "does not leak other users' sessions", %{viewer: viewer} do
      assert [] = ListeningSession.page_for_user(viewer.id, 1, 10, %{q: "Friday"}).entries
    end

    test "next_page_for_user/3 keeps the filters", %{user: user} do
      page = ListeningSession.page_for_user(user.id, 1, 1, %{source: :free})
      assert page.total_entries == 1
      assert ListeningSession.next_page_for_user(user.id, page, %{source: :free}) == page
    end
  end

  describe "delete/1" do
    test "can delete an existing listening session", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})

      ListeningSession.delete(session)

      assert is_nil(ListeningSession.get(session.id))
    end
  end

  describe "active_sessions/1" do
    test "can list all active sessions linked to a viewer", %{viewer: viewer, user: user, album: album} do
      {:ok, _} = Accounts.follow(viewer, user)
      {:ok, session1} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, active_session} = ListeningSession.start(session1)

      sessions = ListeningSession.active_sessions(viewer)

      assert sessions == [active_session]
    end

    test "can list not actives sessions if no followed streamer", %{viewer: viewer, user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, _} = ListeningSession.start(session)

      sessions = ListeningSession.active_sessions(viewer)

      assert sessions == []
    end

    test "can list no actives sessions if no active session", %{viewer: viewer, user: user, album: album} do
      {:ok, _} = Accounts.follow(viewer, user)
      {:ok, _} = ListeningSession.create(%{user_id: user.id, album_id: album.id})

      sessions = ListeningSession.active_sessions(viewer)

      assert sessions == []
    end
  end

  describe "latest_albums/1" do
    setup %{user: user} do
      listen = fn name, day, attrs ->
        tracks = [%Track{provider_ids: %{spotify: "track-#{name}"}, name: name, track_number: 1, duration_ms: 1_000}]
        album = %{provider_ids: %{spotify: name}, name: name, cover_url: attrs[:cover_url], tracks: tracks}
        {:ok, album} = Album.create(album_fixture(album))

        {:ok, session} =
          ListeningSession.create(%{user_id: user.id, album_id: album.id, visibility: attrs[:visibility] || :public})

        session
        |> Ecto.Changeset.change(status: attrs[:status] || :stopped, started_at: DateTime.new!(day, ~T[20:00:00]))
        |> Repo.update!()

        album
      end

      {:ok, %{listen: listen}}
    end

    test "returns the albums of stopped sessions once each, the last listened first", %{user: user, listen: listen} do
      first = listen.("First", ~D[2026-01-01], cover_url: "http://example.com/1.jpg")
      second = listen.("Second", ~D[2026-01-02], cover_url: "http://example.com/2.jpg")

      {:ok, again} = ListeningSession.create(%{user_id: user.id, album_id: first.id, visibility: :public})
      again |> Ecto.Changeset.change(status: :stopped, started_at: ~U[2026-01-03 20:00:00Z]) |> Repo.update!()

      assert Enum.map(ListeningSession.latest_albums(), & &1.id) == [first.id, second.id]
      assert Enum.map(ListeningSession.latest_albums(1), & &1.id) == [first.id]
    end

    test "leaves out private and unfinished sessions, and albums without a cover", %{listen: listen} do
      listen.("Private", ~D[2026-01-01], cover_url: "http://example.com/1.jpg", visibility: :private)
      listen.("Active", ~D[2026-01-02], cover_url: "http://example.com/2.jpg", status: :active)
      listen.("Coverless", ~D[2026-01-03], cover_url: nil)

      assert ListeningSession.latest_albums() == []
    end
  end

  describe "missed_sessions_from_followed/3" do
    test "lists a stopped session from a followed streamer the viewer did not vote in", %{
      viewer: viewer,
      user: user,
      album: album
    } do
      {:ok, _} = Accounts.follow(viewer, user)
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)
      {:ok, session} = ListeningSession.stop(session)

      sessions = ListeningSession.missed_sessions_from_followed(viewer, "twitch_viewer_1")

      assert sessions == [session]
    end

    test "excludes a stopped session the viewer voted in", %{viewer: viewer, user: user, album: album} do
      {:ok, _} = Accounts.follow(viewer, user)
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)
      {:ok, session} = ListeningSession.stop(session)

      vote_fixture(%{
        viewer_id: "twitch_viewer_1",
        session_id: session.id,
        track_id: hd(session.album.tracks).id,
        value: "8"
      })

      sessions = ListeningSession.missed_sessions_from_followed(viewer, "twitch_viewer_1")

      assert sessions == []
    end

    test "excludes sessions that are not stopped", %{viewer: viewer, user: user, album: album} do
      {:ok, _} = Accounts.follow(viewer, user)
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, _session} = ListeningSession.start(session)

      sessions = ListeningSession.missed_sessions_from_followed(viewer, "twitch_viewer_1")

      assert sessions == []
    end

    test "excludes sessions from streamers the viewer does not follow", %{user: user, album: album} do
      other_viewer = user_fixture(%{role: :viewer})
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)
      {:ok, _session} = ListeningSession.stop(session)

      sessions = ListeningSession.missed_sessions_from_followed(other_viewer, "twitch_viewer_1")

      assert sessions == []
    end

    test "respects the limit", %{viewer: viewer, user: user} do
      {:ok, _} = Accounts.follow(viewer, user)

      for n <- 1..3 do
        {:ok, album} =
          Album.create(
            album_fixture(%{
              provider_ids: %{spotify: "album_limit_#{n}"},
              tracks: [
                %Track{provider_ids: %{spotify: "track_limit_#{n}_1"}, name: "Track One", track_number: 1, duration_ms: 210_000},
                %Track{provider_ids: %{spotify: "track_limit_#{n}_2"}, name: "Track Two", track_number: 2, duration_ms: 180_000}
              ]
            })
          )

        {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
        {:ok, session} = ListeningSession.start(session)
        {:ok, _session} = ListeningSession.stop(session)
      end

      sessions = ListeningSession.missed_sessions_from_followed(viewer, "twitch_viewer_1", 2)

      assert length(sessions) == 2
    end
  end

  describe "followers_who_missed/1" do
    test "includes a follower who did not vote", %{user: user, album: album} do
      viewer = user_fixture(%{role: :viewer, twitch: %{user_id: "twitch_viewer_missed"}})
      {:ok, _} = Accounts.follow(viewer, user)
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)
      {:ok, session} = ListeningSession.stop(session)

      followers = ListeningSession.followers_who_missed(session)

      assert followers == [viewer.id]
    end

    test "excludes a follower who voted", %{user: user, album: album} do
      viewer = user_fixture(%{role: :viewer, twitch: %{user_id: "twitch_viewer_missed"}})
      {:ok, _} = Accounts.follow(viewer, user)
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)
      {:ok, session} = ListeningSession.stop(session)

      vote_fixture(%{
        viewer_id: "twitch_viewer_missed",
        session_id: session.id,
        track_id: hd(session.album.tracks).id,
        value: "8"
      })

      followers = ListeningSession.followers_who_missed(session)

      assert followers == []
    end

    test "excludes users who do not follow the streamer", %{user: user, album: album} do
      _unrelated_viewer = user_fixture(%{role: :viewer, twitch: %{user_id: "twitch_viewer_unrelated"}})
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)
      {:ok, session} = ListeningSession.stop(session)

      followers = ListeningSession.followers_who_missed(session)

      assert followers == []
    end

    test "excludes followers with no linked Twitch account", %{user: user, album: album} do
      viewer_without_twitch = user_fixture(%{role: :viewer})
      {:ok, _} = Accounts.follow(viewer_without_twitch, user)
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)
      {:ok, session} = ListeningSession.stop(session)

      followers = ListeningSession.followers_who_missed(session)

      assert followers == []
    end
  end

  describe "add_track_marker/1" do
    test "can add a track marker for an album session with a current track", %{
      user: user,
      album: album
    } do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)
      {:ok, session} = ListeningSession.next_track(session)

      {:ok, marker} = ListeningSession.add_track_marker(session)

      assert marker.listening_session_id == session.id
      assert marker.track_id == session.current_track.id
      assert marker.track_number == 1
      assert marker.started_at.__struct__ == DateTime
    end

    test "can add a track marker for a playlist session with a current track", %{
      user: user,
      playlist: playlist
    } do
      track_attrs = %{
        provider: :spotify,
        track_id: "track001",
        album_id: "album001",
        user_id: "spotify_user_123",
        name: "Playlist Track",
        artist: "Test Artist",
        duration_ms: 180_000,
        added_at: NaiveDateTime.utc_now(),
        release_date: ~D[2025-01-01]
      }

      {:ok, track} =
        %Playlist.Track{playlist_id: playlist.id}
        |> Playlist.Track.changeset(track_attrs)
        |> Repo.insert()

      playlist = Playlist.get(playlist.id)

      {:ok, session} =
        ListeningSession.create(%{source: :playlist, user_id: user.id, playlist_id: playlist.id})

      {:ok, session} = ListeningSession.start(session)
      {:ok, session} = ListeningSession.current_track(session, track.id)

      {:ok, marker} = ListeningSession.add_track_marker(session)

      assert marker.listening_session_id == session.id
      assert marker.track_id == track.id
      assert marker.track_number == 1
      assert marker.started_at.__struct__ == DateTime
    end

    test "returns error when trying to add marker without a current track", %{
      user: user,
      album: album
    } do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)

      {:error, reason} = ListeningSession.add_track_marker(session)

      assert reason == :no_current_track
    end

    test "can add multiple markers when tracks change during a session", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)

      # Play first track
      {:ok, session} = ListeningSession.next_track(session)
      {:ok, marker1} = ListeningSession.add_track_marker(session)

      # Play second track
      {:ok, session} = ListeningSession.next_track(session)
      {:ok, marker2} = ListeningSession.add_track_marker(session)

      # Skip back to first track
      {:ok, session} = ListeningSession.previous_track(session)
      {:ok, marker3} = ListeningSession.add_track_marker(session)

      # Verify all markers were created
      assert marker1.track_number == 1
      assert marker2.track_number == 2
      assert marker3.track_number == 1

      # Verify chronological order
      assert DateTime.compare(marker1.started_at, marker2.started_at) in [:lt, :eq]
      assert DateTime.compare(marker2.started_at, marker3.started_at) in [:lt, :eq]
    end

    test "viewer_url/2 returns absolute URL with username and share_token", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})

      url = ListeningSession.viewer_url(session, "streamer1")

      assert url =~ "//localhost/sessions/streamer1/#{session.share_token}"
    end

    test "track markers are deleted when session is deleted", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
      {:ok, session} = ListeningSession.start(session)
      {:ok, session} = ListeningSession.next_track(session)
      {:ok, marker} = ListeningSession.add_track_marker(session)

      # Verify marker exists
      assert Repo.get(TrackMarker, marker.id) != nil

      # Delete session
      ListeningSession.delete(session)

      # Verify marker is also deleted (cascade delete)
      assert Repo.get(TrackMarker, marker.id) == nil
    end
  end

  describe "submitter/1" do
    test "returns the submitter stored in options", %{user: user} do
      {:ok, single} = Single.create(single_fixture())

      {:ok, session} =
        ListeningSession.create(%{
          user_id: user.id,
          source: :track,
          single_id: single.id,
          options: %{"submitter" => "Alice"}
        })

      assert ListeningSession.submitter(session) == "Alice"
    end

    test "returns nil when no submitter is stored", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})

      assert ListeningSession.submitter(session) == nil
    end
  end

  describe "option/3" do
    test "returns the value stored under the given key", %{user: user, album: album} do
      {:ok, session} =
        ListeningSession.create(%{user_id: user.id, album_id: album.id, options: %{"autostart" => false}})

      assert ListeningSession.option(session, "autostart") == false
    end

    test "returns the given default when the key is absent", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id, options: %{}})

      assert ListeningSession.option(session, "missing_key", :fallback) == :fallback
    end

    test "returns nil by default when the key is absent and no default given", %{user: user, album: album} do
      {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id, options: %{}})

      assert ListeningSession.option(session, "missing_key") == nil
    end
  end
end
