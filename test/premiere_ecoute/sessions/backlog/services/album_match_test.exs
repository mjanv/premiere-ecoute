defmodule PremiereEcoute.Sessions.Backlog.Services.AlbumMatchTest do
  use PremiereEcoute.DataCase, async: true

  import Hammox

  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Sessions.Backlog.Entry
  alias PremiereEcoute.Sessions.Backlog.Services.AlbumMatch

  setup :verify_on_exit!

  defp pick(attrs) do
    struct!(%Entry{artist: "Rosalía", name: "Lux", inserted_at: ~U[2027-01-02 10:00:00Z]}, attrs)
  end

  defp album(id, name, artist, overrides \\ %{}) do
    struct!(
      %Album{
        provider_ids: %{spotify: id},
        name: name,
        artists: [%Artist{name: artist}],
        artist: %Artist{name: artist},
        release_date: ~D[2027-05-14],
        cover_url: "https://c/#{id}.jpg",
        total_tracks: 12,
        tracks: []
      },
      overrides
    )
  end

  defp ids(albums), do: Enum.map(albums, & &1.album_id)

  describe "candidates/1 with a title" do
    test "searches the artist and the title" do
      expect(SpotifyApi.Mock, :search_albums, fn "Rosalía Lux" -> {:ok, [album("lux", "LUX", "ROSALÍA")]} end)

      assert {:ok, [candidate]} = AlbumMatch.candidates(pick(%{}))

      assert candidate == %{
               album_id: "lux",
               name: "LUX",
               artist: "ROSALÍA",
               cover_url: "https://c/lux.jpg",
               release_date: ~D[2027-05-14],
               total_tracks: 12
             }
    end

    test "gives the error of Spotify" do
      expect(SpotifyApi.Mock, :search_albums, fn _ -> {:error, "down"} end)

      assert AlbumMatch.candidates(pick(%{})) == {:error, "down"}
    end
  end

  describe "candidates/1 with only an artist" do
    test "lists their albums since the start of the expected period, the latest first" do
      expect(SpotifyApi.Mock, :get_artist_albums, fn "5pKC" ->
        {:ok,
         [
           %{
             provider_ids: %{spotify: "old"},
             name: "ANTI",
             artists: [%Artist{name: "Rihanna"}],
             release_date: ~D[2016-01-28],
             cover_url: nil,
             total_tracks: 13
           },
           %{
             provider_ids: %{spotify: "r9"},
             name: "R9",
             artists: [%Artist{name: "Rihanna"}],
             release_date: ~D[2027-03-05],
             cover_url: nil,
             total_tracks: 14
           },
           %{
             provider_ids: %{spotify: "r10"},
             name: "R10",
             artists: [%Artist{name: "Rihanna"}],
             release_date: ~D[2027-09-01],
             cover_url: nil,
             total_tracks: 14
           }
         ]}
      end)

      pick = pick(%{artist: "Rihanna", artist_id: "5pKC", name: nil, release_date: ~D[2027-01-01], release_precision: :year})

      assert {:ok, albums} = AlbumMatch.candidates(pick)
      assert ids(albums) == ["r10", "r9"]
    end

    test "without an idea of the release, lists what came out since the entry was added" do
      expect(SpotifyApi.Mock, :search_albums, fn "artist:\"Rihanna\" year:2027-2028" ->
        {:ok,
         [
           album("before", "Before", "Rihanna", %{release_date: ~D[2027-01-01]}),
           album("other", "Tribute", "Rihanna Tribute Band"),
           album("r9", "R9", "Rihanna")
         ]}
      end)

      assert {:ok, albums} = AlbumMatch.candidates(pick(%{artist: "Rihanna", name: nil}))
      assert ids(albums) == ["r9"]
    end
  end

  describe "exact/2" do
    defp exact(pick, albums) do
      with {:ok, %{album_id: id}} <- AlbumMatch.exact(pick, Enum.map(albums, &AlbumMatch.to_entry/1)), do: id
    end

    test "is the only album with this title and artist, whatever the case and accents" do
      assert exact(pick(%{}), [album("lux", "LUX", "Rosalia"), album("deluxe", "LUX (Deluxe)", "ROSALÍA")]) == "lux"
    end

    test "is none when two albums match" do
      assert exact(pick(%{}), [album("a", "Lux", "Rosalía"), album("b", "Lux", "Rosalía")]) == :none
    end

    test "is none for another artist, another title or an advance single" do
      assert exact(pick(%{}), [album("a", "Lux", "Someone")]) == :none
      assert exact(pick(%{}), [album("a", "Lux II", "Rosalía")]) == :none
      assert exact(pick(%{}), [album("a", "Lux", "Rosalía", %{total_tracks: 3})]) == :none
    end

    test "is none for an album that came out before the expected period" do
      pick = pick(%{release_date: ~D[2027-04-01], release_precision: :quarter})

      assert exact(pick, [album("a", "Lux", "Rosalía", %{release_date: ~D[2011-01-01]})]) == :none
      assert exact(pick, [album("a", "Lux", "Rosalía", %{release_date: ~D[2027-04-02]})]) == "a"
    end

    test "is always none without a title" do
      assert exact(pick(%{name: nil}), [album("a", "Lux", "Rosalía")]) == :none
    end
  end

  describe "album_id/1" do
    test "reads the identifier of a link, a URI or an identifier" do
      id = "7aJuG4TFXa2hmE4z1yxc3n"

      for text <- [
            id,
            " #{id} ",
            "spotify:album:#{id}",
            "https://open.spotify.com/album/#{id}",
            "https://open.spotify.com/intl-fr/album/#{id}?si=abc"
          ] do
        assert AlbumMatch.album_id(text) == {:ok, id}
      end
    end

    test "refuses the rest" do
      for text <- [
            "",
            "Lux",
            "https://open.spotify.com/track/7aJuG4TFXa2hmE4z1yxc3n",
            "https://open.spotify.com/prerelease/7aJuG4TFXa2hmE4z1yxc3n",
            nil
          ] do
        assert AlbumMatch.album_id(text) == :error
      end
    end
  end
end
