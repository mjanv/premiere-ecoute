defmodule PremiereEcoute.Radio.Workers.LinkProviderTrackTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Apis.MusicProvider.DeezerApi.Mock, as: DeezerApi
  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi.Mock, as: SpotifyApi
  alias PremiereEcoute.Radio
  alias PremiereEcoute.Radio.Workers.LinkProviderTrack

  # Insert the track in manual mode so the scheduled worker job is not executed immediately.
  defp radio_track_fixture(provider, provider_ids) do
    user = user_fixture()

    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, track} =
        Radio.insert_track(user.id, provider, %{
          provider_ids: provider_ids,
          name: "Around the World",
          artist: "Daft Punk",
          album: "Homework",
          duration_ms: 429_533,
          started_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

      track
    end)
  end

  describe "perform/1" do
    test "resolves deezer_id when only spotify_id is known" do
      track = radio_track_fixture("spotify", %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"})

      expect(DeezerApi, :search_tracks, fn _query ->
        {:ok, [%PremiereEcoute.Discography.Album.Track{provider_ids: %{deezer: "3135556"}, name: "Around the World"}]}
      end)

      :ok = perform_job(LinkProviderTrack, %{radio_track_id: track.id, provider: "spotify"})

      track = Radio.get_track(track.id)
      assert track.provider_ids == %{spotify: "1pKYYY0dkg23sQQXi0Q5zN", deezer: "3135556"}
    end

    test "resolves spotify_id when only deezer_id is known" do
      track = radio_track_fixture("deezer", %{deezer: "3135556"})

      expect(SpotifyApi, :search_tracks, fn [query: "Daft Punk Around the World"] ->
        {:ok,
         [
           %PremiereEcoute.Discography.Album.Track{
             provider_ids: %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"},
             name: "Around the World"
           }
         ]}
      end)

      :ok = perform_job(LinkProviderTrack, %{radio_track_id: track.id, provider: "deezer"})

      track = Radio.get_track(track.id)
      assert track.provider_ids == %{deezer: "3135556", spotify: "1pKYYY0dkg23sQQXi0Q5zN"}
    end

    test "does nothing when all known provider ids are already present" do
      track = radio_track_fixture("spotify", %{spotify: "1pKYYY0dkg23sQQXi0Q5zN", deezer: "3135556"})

      :ok = perform_job(LinkProviderTrack, %{radio_track_id: track.id, provider: "spotify"})

      track = Radio.get_track(track.id)
      assert track.provider_ids == %{spotify: "1pKYYY0dkg23sQQXi0Q5zN", deezer: "3135556"}
    end

    test "does nothing when search returns empty results" do
      track = radio_track_fixture("spotify", %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"})

      expect(DeezerApi, :search_tracks, fn _query -> {:ok, []} end)

      :ok = perform_job(LinkProviderTrack, %{radio_track_id: track.id, provider: "spotify"})

      track = Radio.get_track(track.id)
      assert track.provider_ids == %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"}
    end
  end

  describe "perform/1 match validation" do
    alias PremiereEcoute.Discography.Album.Track

    test "ignores a hit with a dissimilar title" do
      track = radio_track_fixture("spotify", %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"})

      expect(DeezerApi, :search_tracks, fn _query ->
        {:ok, [%Track{provider_ids: %{deezer: "999"}, name: "Completely Different Song"}]}
      end)

      :ok = perform_job(LinkProviderTrack, %{radio_track_id: track.id, provider: "spotify"})

      assert Radio.get_track(track.id).provider_ids == %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"}
    end

    test "ignores a hit whose duration is far from the track" do
      track = radio_track_fixture("spotify", %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"})

      expect(DeezerApi, :search_tracks, fn _query ->
        {:ok, [%Track{provider_ids: %{deezer: "999"}, name: "Around the World", duration_ms: 200_000}]}
      end)

      :ok = perform_job(LinkProviderTrack, %{radio_track_id: track.id, provider: "spotify"})

      assert Radio.get_track(track.id).provider_ids == %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"}
    end

    test "does not store nil when the hit has no id for the provider" do
      track = radio_track_fixture("spotify", %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"})

      expect(DeezerApi, :search_tracks, fn _query ->
        {:ok, [%Track{provider_ids: %{spotify: "other"}, name: "Around the World"}]}
      end)

      :ok = perform_job(LinkProviderTrack, %{radio_track_id: track.id, provider: "spotify"})

      assert Radio.get_track(track.id).provider_ids == %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"}
    end

    test "skips a bad first hit and stores the next valid one" do
      track = radio_track_fixture("spotify", %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"})

      expect(DeezerApi, :search_tracks, fn _query ->
        {:ok,
         [
           %Track{provider_ids: %{deezer: "bad"}, name: "Other"},
           %Track{provider_ids: %{deezer: "3135556"}, name: "Around the World", duration_ms: 429_000}
         ]}
      end)

      :ok = perform_job(LinkProviderTrack, %{radio_track_id: track.id, provider: "spotify"})

      assert Radio.get_track(track.id).provider_ids[:deezer] == "3135556"
    end
  end

  describe "scheduling" do
    test "is scheduled 15 seconds after a track is inserted" do
      user = user_fixture()

      Oban.Testing.with_testing_mode(:manual, fn ->
        Radio.insert_track(user.id, "spotify", %{
          provider_ids: %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"},
          name: "Around the World",
          artist: "Daft Punk",
          duration_ms: 429_533,
          started_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

        assert_enqueued worker: LinkProviderTrack,
                        scheduled_at: {DateTime.utc_now() |> DateTime.add(15, :second), delta: 5}
      end)
    end

    test "is not scheduled when insert is a consecutive duplicate" do
      user = user_fixture()
      started_at = DateTime.utc_now() |> DateTime.truncate(:second)

      track_data = %{
        provider_ids: %{spotify: "1pKYYY0dkg23sQQXi0Q5zN"},
        name: "Around the World",
        artist: "Daft Punk",
        duration_ms: 429_533,
        started_at: started_at
      }

      Oban.Testing.with_testing_mode(:manual, fn ->
        Radio.insert_track(user.id, "spotify", track_data)
        {:error, :consecutive_duplicate} = Radio.insert_track(user.id, "spotify", track_data)

        assert [_] = all_enqueued(worker: LinkProviderTrack)
      end)
    end
  end
end
