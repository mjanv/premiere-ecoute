defmodule PremiereEcoute.Discography.Services.EnrichProviderIdsTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Apis.MusicMetadata.GeniusApi.Mock, as: GeniusApi
  alias PremiereEcoute.Apis.MusicMetadata.WikipediaApi.Mock, as: WikipediaApi
  alias PremiereEcoute.Apis.MusicProvider.DeezerApi.Mock, as: DeezerApi
  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi.Mock, as: SpotifyApi
  alias PremiereEcoute.Apis.MusicProvider.TidalApi.Mock, as: TidalApi
  alias PremiereEcoute.Apis.Video.YoutubeApi.Mock, as: YoutubeApi
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Discography.Services.EnrichAlbum
  alias PremiereEcoute.Discography.Services.EnrichArtist
  alias PremiereEcoute.Youtube.Channel

  defp ram_album(provider_ids) do
    {:ok, artist} = Artist.create_if_not_exists(%{name: "Daft Punk"})

    {:ok, album} =
      Album.create(%Album{
        name: "Random Access Memories",
        provider_ids: provider_ids,
        artists: [artist],
        release_date: ~D[2013-05-17],
        cover_url: "https://example.com/cover.jpg",
        total_tracks: 1,
        tracks: [%Album.Track{provider_ids: %{spotify: "t1"}, name: "Give Life Back", track_number: 1, duration_ms: 275_000}]
      })

    album
  end

  defp stub_album_apis(overrides) do
    stub(WikipediaApi, :search, fn _ -> {:ok, []} end)
    stub(SpotifyApi, :search_albums, fn _ -> overrides[:spotify] || {:ok, []} end)
    stub(DeezerApi, :search_album, fn _, _ -> overrides[:deezer] || {:ok, []} end)
    stub(TidalApi, :search_album, fn _, _ -> overrides[:tidal] || {:ok, []} end)
  end

  describe "enrich_album/1 provider ids" do
    test "keeps every stored id when all lookups fail" do
      ids = %{spotify: "sp", deezer: "dz", tidal: "td"}
      album = ram_album(ids)
      stub_album_apis(spotify: {:error, :timeout}, deezer: {:error, :timeout}, tidal: {:error, :timeout})

      {:ok, updated} = EnrichAlbum.enrich_album(album)

      assert updated.provider_ids == ids
    end

    test "does not record nil for a failed lookup on an absent key" do
      album = ram_album(%{spotify: "sp"})
      stub_album_apis(deezer: {:error, :timeout})

      {:ok, updated} = EnrichAlbum.enrich_album(album)

      refute Map.has_key?(updated.provider_ids, :deezer)
    end

    test "keeps a stored id when the lookup finds nothing" do
      album = ram_album(%{spotify: "sp", deezer: "dz"})
      stub_album_apis([])

      {:ok, updated} = EnrichAlbum.enrich_album(album)

      assert updated.provider_ids[:spotify] == "sp"
      assert updated.provider_ids[:deezer] == "dz"
    end

    test "never replaces a stored id with another one" do
      album = ram_album(%{spotify: "sp", deezer: "dz"})
      stub_album_apis(deezer: {:ok, [%{deezer_id: "other", name: "Random Access Memories"}]})

      {:ok, updated} = EnrichAlbum.enrich_album(album)

      assert updated.provider_ids[:deezer] == "dz"
    end

    test "fills a nil id" do
      album = ram_album(%{spotify: "sp", deezer: nil})
      stub_album_apis(deezer: {:ok, [%{deezer_id: "dz", name: "Random Access Memories"}]})

      {:ok, updated} = EnrichAlbum.enrich_album(album)

      assert updated.provider_ids[:deezer] == "dz"
    end

    test "accepts a spotify hit whose title only differs by punctuation" do
      album = ram_album(%{})

      stub_album_apis(
        spotify:
          {:ok, [%Album{name: "Random Access Memories.", provider_ids: %{spotify: "sp"}, artists: [%Artist{name: "Daft Punk"}]}]}
      )

      {:ok, updated} = EnrichAlbum.enrich_album(album)

      assert updated.provider_ids[:spotify] == "sp"
    end

    test "rejects a spotify hit with a dissimilar title" do
      album = ram_album(%{})
      stub_album_apis(spotify: {:ok, [%Album{name: "Homework", provider_ids: %{spotify: "wrong"}}]})

      {:ok, updated} = EnrichAlbum.enrich_album(album)

      assert updated.provider_ids[:spotify] == nil
    end

    test "rejects a spotify hit by another artist" do
      album = ram_album(%{})

      stub_album_apis(
        spotify:
          {:ok,
           [%Album{name: "Random Access Memories", provider_ids: %{spotify: "wrong"}, artists: [%Artist{name: "Metallica"}]}]}
      )

      {:ok, updated} = EnrichAlbum.enrich_album(album)

      assert updated.provider_ids[:spotify] == nil
    end
  end

  defp nirvana(provider_ids) do
    {:ok, artist} = Artist.create(%Artist{name: "Nirvana", provider_ids: provider_ids})
    artist
  end

  defp stub_artist_apis(overrides) do
    stub(WikipediaApi, :search, fn _ -> {:ok, []} end)
    stub(GeniusApi, :search_artist, fn _ -> {:ok, nil} end)
    stub(SpotifyApi, :search_artist, fn _ -> overrides[:spotify] || {:error, :not_found} end)
    stub(DeezerApi, :search_artist, fn _ -> overrides[:deezer] || {:ok, []} end)
    stub(TidalApi, :search_artist, fn _ -> overrides[:tidal] || {:ok, []} end)
    stub(YoutubeApi, :search_artist, fn _ -> overrides[:youtube] || {:ok, []} end)
    stub(SpotifyApi, :get_artist, fn _ -> {:ok, %Artist{name: "Nirvana", images: []}} end)
  end

  describe "enrich_artist/1 provider ids" do
    test "does not re-point the spotify id of an existing artist" do
      artist = nirvana(%{spotify: "original"})
      stub_artist_apis(spotify: {:ok, %{id: "homonym"}})

      {:ok, updated} = EnrichArtist.enrich_artist(artist)

      assert updated.provider_ids[:spotify] == "original"
    end

    test "keeps every stored id when all lookups fail" do
      ids = %{spotify: "sp", deezer: "dz", tidal: "td", youtube_music: "yt"}
      artist = nirvana(ids)

      stub_artist_apis(
        spotify: {:error, :timeout},
        deezer: {:error, :timeout},
        tidal: {:error, :timeout},
        youtube: {:error, :timeout}
      )

      {:ok, updated} = EnrichArtist.enrich_artist(artist)

      assert updated.provider_ids == ids
    end

    test "does not record nil for a failed lookup on an absent key" do
      artist = nirvana(%{spotify: "sp"})
      stub_artist_apis(deezer: {:error, :timeout})

      {:ok, updated} = EnrichArtist.enrich_artist(artist)

      refute Map.has_key?(updated.provider_ids, :deezer)
    end

    test "keeps a stored id when the lookup finds nothing" do
      artist = nirvana(%{spotify: "sp", deezer: "dz"})
      stub_artist_apis([])

      {:ok, updated} = EnrichArtist.enrich_artist(artist)

      assert updated.provider_ids[:deezer] == "dz"
    end

    test "rejects hits whose name is dissimilar" do
      artist = nirvana(%{spotify: "sp"})

      stub_artist_apis(
        deezer: {:ok, [%{deezer_id: "wrong", name: "Metallica"}]},
        tidal: {:ok, [%{tidal_id: "wrong", name: "Metallica"}]},
        youtube: {:ok, [%Channel{id: "wrong", title: "Metallica"}]}
      )

      {:ok, updated} = EnrichArtist.enrich_artist(artist)

      assert updated.provider_ids[:deezer] == nil
      assert updated.provider_ids[:tidal] == nil
      assert updated.provider_ids[:youtube_music] == nil
    end

    test "picks the first similar hit among several" do
      artist = nirvana(%{spotify: "sp"})
      stub_artist_apis(deezer: {:ok, [%{deezer_id: "wrong", name: "Metallica"}, %{deezer_id: "dz", name: "Nirvana"}]})

      {:ok, updated} = EnrichArtist.enrich_artist(artist)

      assert updated.provider_ids[:deezer] == "dz"
    end
  end
end
