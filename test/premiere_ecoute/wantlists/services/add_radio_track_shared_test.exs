defmodule PremiereEcoute.Wantlists.Services.AddTrackSharedTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Album.Track
  alias PremiereEcoute.Wantlists

  test "adds the oldest album when the track is on several releases" do
    user = user_fixture(%{role: :viewer})
    shared = fn n -> %Track{provider_ids: %{spotify: "shared001"}, name: "Shared", track_number: n, duration_ms: 1_000} end

    {:ok, single} =
      Album.create(album_fixture(%{provider_ids: %{spotify: "single001"}, total_tracks: 1, tracks: [shared.(1)]}))

    {:ok, _album} =
      Album.create(album_fixture(%{provider_ids: %{spotify: "album001"}, total_tracks: 1, tracks: [shared.(2)]}))

    assert {:ok, item} = Wantlists.add_radio_track(user.id, "shared001")
    assert item.album_id == single.id
  end
end
