defmodule PremiereEcoute.Radio.Workers.TrackSpotifyPlaybackUniquenessTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Radio.Workers.TrackSpotifyPlayback

  test "a second start for the same user does not create a parallel chain" do
    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, first} = TrackSpotifyPlayback.now(%{user_id: 1})
      {:ok, second} = TrackSpotifyPlayback.now(%{user_id: 1})

      assert second.conflict?
      assert second.id == first.id
      assert length(all_enqueued(worker: TrackSpotifyPlayback)) == 1
    end)
  end

  test "different users get their own chain" do
    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, _} = TrackSpotifyPlayback.now(%{user_id: 1})
      {:ok, other} = TrackSpotifyPlayback.now(%{user_id: 2})

      refute other.conflict?
      assert length(all_enqueued(worker: TrackSpotifyPlayback)) == 2
    end)
  end
end
