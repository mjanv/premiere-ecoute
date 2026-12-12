defmodule PremiereEcoute.Discography.AlbumSharedTracksTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Album.Track

  # Spotify returns the same track ID when a song is released on a single and then on an album.
  defp single_release_fixture do
    album_fixture(%{
      provider_ids: %{spotify: "single001"},
      name: "Shared Song",
      total_tracks: 1,
      tracks: [%Track{provider_ids: %{spotify: "shared001"}, name: "Shared Song", track_number: 1, duration_ms: 188_000}]
    })
  end

  defp album_with_shared_track_fixture do
    album_fixture(%{
      provider_ids: %{spotify: "album001"},
      name: "Full Album",
      total_tracks: 2,
      tracks: [
        %Track{provider_ids: %{spotify: "track001"}, name: "Track One", track_number: 1, duration_ms: 210_000},
        %Track{provider_ids: %{spotify: "shared001"}, name: "Shared Song", track_number: 2, duration_ms: 188_000}
      ]
    })
  end

  describe "create/1 with a track already saved on another release" do
    test "creates the album when one of its tracks is on an existing single" do
      {:ok, _single} = Album.create(single_release_fixture())

      assert {:ok, %Album{provider_ids: %{spotify: "album001"}, tracks: tracks}} =
               Album.create(album_with_shared_track_fixture())

      assert ["track001", "shared001"] = Enum.map(tracks, & &1.provider_ids.spotify)
    end

    test "keeps the single and its tracks untouched" do
      {:ok, single} = Album.create(single_release_fixture())
      {:ok, _album} = Album.create(album_with_shared_track_fixture())

      assert %Album{tracks: [%Track{provider_ids: %{spotify: "shared001"}}]} = Album.get(single.id)
    end

    test "still rejects the same track twice on one album" do
      duplicated =
        album_fixture(%{
          provider_ids: %{spotify: "album002"},
          total_tracks: 2,
          tracks: [
            %Track{provider_ids: %{spotify: "dup001"}, name: "One", track_number: 1, duration_ms: 1_000},
            %Track{provider_ids: %{spotify: "dup001"}, name: "Two", track_number: 2, duration_ms: 1_000}
          ]
        })

      assert {:error, %Ecto.Changeset{}} = Album.create(duplicated)
    end
  end

  describe "Track.find_by_provider/2 with a track on several releases" do
    test "returns one of the tracks instead of raising" do
      {:ok, _single} = Album.create(single_release_fixture())
      {:ok, _album} = Album.create(album_with_shared_track_fixture())

      assert %Track{provider_ids: %{spotify: "shared001"}} = Track.find_by_provider("shared001", :spotify)
    end
  end
end
