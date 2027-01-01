defmodule PremiereEcoute.Sessions.Backlog.Workers.FindPlannedAlbumTest do
  use PremiereEcoute.DataCase, async: false

  import Hammox

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.Backlog.Workers.FindPlannedAlbum

  setup :verify_on_exit!

  @day ~D[2027-05-14]

  defp streamer(timezone \\ "Europe/Paris") do
    {:ok, user} = User.edit_user_profile(user_fixture(%{role: :streamer}), %{timezone: timezone})
    PremiereEcouteCore.FeatureFlag.enable(:backlog, for_actor: user)
    user
  end

  defp planned(user, attrs \\ %{}, day \\ @day) do
    {:ok, pick} = Backlog.add_entry(user.id, Map.merge(%{artist: "Rosalía", name: "Lux", release: "2027-05-14"}, attrs))
    {:ok, pick} = Backlog.plan_entry(user.id, pick.id, day)
    pick
  end

  defp album(attrs \\ %{}) do
    %{provider_ids: %{spotify: "lux"}, name: "LUX", artists: [%Artist{name: "ROSALÍA"}], release_date: @day, total_tracks: 15}
    |> Map.merge(attrs)
    |> album_fixture()
    |> Album.put_artist()
  end

  defp get(pick), do: pick.user_id |> Backlog.get_entry(pick.id) |> elem(1)
  defp search(pick), do: FindPlannedAlbum.perform(%Oban.Job{args: %{"user_id" => pick.user_id, "entry_id" => pick.id}})

  describe "due_for_search/1" do
    test "gives the entries of the day where it is 6 AM" do
      paris = planned(streamer())
      tokyo = planned(streamer("Asia/Tokyo"))

      # 04:00 UTC is 6 AM in Paris in May, 21:00 UTC the day before in Tokyo
      assert [%{id: id}] = Backlog.due_for_search(~U[2027-05-14 04:00:04Z])
      assert id == paris.id
      assert [%{id: id}] = Backlog.due_for_search(~U[2027-05-13 21:00:04Z])
      assert id == tokyo.id
      assert [] = Backlog.due_for_search(~U[2027-05-14 05:00:04Z])
      assert [] = Backlog.due_for_search(~U[2027-05-15 04:00:04Z])
    end

    test "leaves those on Spotify, and those without a day" do
      user = streamer()
      planned(user, %{album_id: "lux", release: nil})
      {:ok, _} = Backlog.add_entry(user.id, %{artist: "Adele", name: "35"})

      assert [] = Backlog.due_for_search(~U[2027-05-14 04:00:00Z])
    end
  end

  describe "the search" do
    test "links the album when there is no doubt" do
      pick = planned(streamer())
      expect(SpotifyApi.Mock, :search_albums, fn "Rosalía Lux" -> {:ok, [album()]} end)

      assert :ok = search(pick)
      assert %{album_id: "lux", planned_on: @day} = pick = get(pick)
      assert Backlog.warnings(pick) == []
    end

    test "says it is to find when nothing, or an advance single, matches" do
      for found <- [[], [album(%{total_tracks: 1})], [album(), album(%{provider_ids: %{spotify: "deluxe"}})]] do
        pick = planned(streamer())
        expect(SpotifyApi.Mock, :search_albums, fn _ -> {:ok, found} end)

        assert :ok = search(pick)
        assert %{album_id: nil} = pick = get(pick)
        assert Backlog.warnings(pick) == [:to_find]
      end
    end

    test "never links the album of an entry with only an artist" do
      pick = planned(streamer(), %{name: nil, artist_id: "r"})

      assert :ok = search(pick)
      assert Backlog.warnings(get(pick)) == [:to_find]
    end

    test "is tried again after an error, which does not make it to find" do
      pick = planned(streamer())
      expect(SpotifyApi.Mock, :search_albums, fn _ -> {:error, "down"} end)

      assert {:error, _} = search(pick)
      refute :to_find in Backlog.warnings(get(pick))
    end

    test "does nothing when the entry is gone, or already has its album" do
      pick = planned(streamer())
      {:ok, _} = Backlog.link_album(pick.user_id, pick.id, %{album_id: "x", name: "Lux", artist: "Rosalía"})
      assert :ok = search(pick)

      Backlog.remove_entry(pick.user_id, pick.id)
      assert :ok = search(pick)
    end
  end

  test "an entry is no longer to find once its day or its title changes" do
    for change <- [
          &Backlog.plan_entry(&1.user_id, &1.id, Date.add(@day, 7)),
          &Backlog.update_entry(&1.user_id, &1.id, %{name: "Luz"})
        ] do
      pick = planned(streamer())
      {:ok, _} = Backlog.mark_to_find(pick)
      {:ok, pick} = change.(get(pick))
      refute :to_find in Backlog.warnings(pick)
    end
  end

  test "moving an album inside its day keeps it to find" do
    pick = planned(streamer())
    {:ok, _} = Backlog.mark_to_find(pick)
    {:ok, pick} = Backlog.plan_entry(pick.user_id, pick.id, @day)
    assert :to_find in Backlog.warnings(pick)
  end

  test "each hour, the entries of those at 6 AM are searched" do
    user = streamer("Etc/UTC")
    now = DateTime.utc_now()
    pick = planned(user, %{}, DateTime.to_date(now))
    due? = now.hour == 6
    if due?, do: expect(SpotifyApi.Mock, :search_albums, fn _ -> {:ok, []} end)

    assert :ok = FindPlannedAlbum.perform(%Oban.Job{args: %{}})
    assert :to_find in Backlog.warnings(get(pick)) == due?
  end
end
