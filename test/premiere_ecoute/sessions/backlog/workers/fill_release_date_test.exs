defmodule PremiereEcoute.Sessions.Backlog.Workers.FillReleaseDateTest do
  use PremiereEcoute.DataCase, async: false

  import Hammox

  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.Backlog.Workers.FillReleaseDate

  setup :verify_on_exit!

  defp entry(attrs) do
    {:ok, entry} = Backlog.add_entry(user_fixture(%{role: :streamer}).id, attrs)
    entry
  end

  defp fill(entry), do: FillReleaseDate.perform(%Oban.Job{args: %{"user_id" => entry.user_id, "entry_id" => entry.id}})
  defp get(entry), do: entry.user_id |> Backlog.get_entry(entry.id) |> elem(1)

  test "gives its release date to an album of Spotify, and changes nothing else" do
    entry = entry(%{album_id: "ok", name: "OK Computer", artist: "Radiohead"})
    Backlog.subscribe(entry.user_id)

    expect(SpotifyApi.Mock, :get_album, fn "ok" ->
      {:ok, album_fixture(%{provider_ids: %{spotify: "ok"}, name: "OK Computer (Remastered)", release_date: ~D[1997-05-28]})}
    end)

    assert :ok = fill(entry)
    assert %{release_date: ~D[1997-05-28], release_precision: :day, name: "OK Computer", artist: "Radiohead"} = get(entry)
    assert_received :backlog_changed
  end

  test "asks nothing for an album that has its date, is not on Spotify, or is gone" do
    dated = entry(%{album_id: "ok", name: "OK Computer", artist: "Radiohead", release_date: ~D[1997-05-28]})
    coming = entry(%{artist: "Rihanna"})
    gone = entry(%{album_id: "gone", name: "Gone", artist: "Someone"})
    {:ok, _entry} = Backlog.remove_entry(gone.user_id, gone.id)

    for entry <- [dated, coming, gone], do: assert(:ok = fill(entry))
  end

  test "is tried again when Spotify fails" do
    entry = entry(%{album_id: "ok", name: "OK Computer", artist: "Radiohead"})
    expect(SpotifyApi.Mock, :get_album, fn "ok" -> {:error, "Spotify is down"} end)

    assert {:error, "Spotify is down"} = fill(entry)
  end
end
