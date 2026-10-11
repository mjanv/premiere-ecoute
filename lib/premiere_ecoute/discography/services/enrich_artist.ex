defmodule PremiereEcoute.Discography.Services.EnrichArtist do
  @moduledoc """
  Enriches an artist record with external links and provider IDs from third-party sources.

  Each source is fetched independently. All providers are always queried, but provider IDs are only filled when the key is absent or nil: a stored ID (for instance the Spotify ID the artist was created from) is never overwritten, neither by another ID nor by nil. A failed lookup (`{:error, _}`) is skipped and leaves the stored value untouched, while an empty answer records nil for an absent key. Search hits are validated on the artist name with a Jaro similarity filter. External links are refreshed when a new one is found and never erased.

  The artist's name is used for all lookups.
  """

  alias PremiereEcoute.Apis
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Discography.Services.Enrichment
  alias PremiereEcoute.Discography.Supervisor

  @doc """
  Enriches an artist with all available external data.

  Runs each enrichment source independently. Returns `{:ok, artist}` with the
  final state of the artist after all sources have been attempted.
  """
  @spec enrich_artist(Artist.t()) :: {:ok, Artist.t()} | {:error, term()}
  def enrich_artist(%Artist{} = artist) do
    external_links =
      [:wikipedia, :genius]
      |> Supervisor.async(fn k -> {k, enrich(k, artist)} end)
      |> Enum.into(%{})
      |> then(&Enrichment.merge_links(artist.external_links, &1))

    provider_ids =
      [:spotify, :deezer, :tidal, :youtube_music]
      |> Supervisor.async(fn k -> {k, enrich(k, artist)} end)
      |> Enum.into(%{})
      |> then(&Enrichment.merge_ids(artist.provider_ids, &1))

    images = fetch_images(artist)

    Artist.update(artist, %{external_links: external_links, provider_ids: provider_ids, images: images})
  end

  defp fetch_images(%Artist{images: images}) when images != [], do: Enum.map(images, &Map.from_struct/1)

  defp fetch_images(%Artist{provider_ids: %{spotify: spotify_id}}) do
    case Apis.spotify().get_artist(spotify_id) do
      {:ok, fetched} -> Enum.map(fetched.images, &Map.from_struct/1)
      {:error, _} -> []
    end
  end

  defp fetch_images(%Artist{}), do: []

  defp enrich(:wikipedia, %Artist{name: name}) do
    case Apis.wikipedia().search(artist: name) do
      {:ok, [%{url: url} | _]} -> {:found, url}
      {:ok, []} -> :not_found
      {:error, _reason} -> :skip
    end
  end

  defp enrich(:genius, %Artist{name: name}) do
    case Apis.genius().search_artist(name) do
      {:ok, %{url: url}} -> {:found, url}
      {:ok, nil} -> :not_found
      {:error, _reason} -> :skip
    end
  end

  defp enrich(:deezer, %Artist{name: name}) do
    case Apis.deezer().search_artist(name) do
      {:ok, hits} -> find(hits, :deezer_id, :name, name)
      {:error, _reason} -> :skip
    end
  end

  # The Spotify search returns the top hit with its ID only, so it cannot be validated by name
  defp enrich(:spotify, %Artist{name: name}) do
    case Apis.spotify().search_artist(name) do
      {:ok, %{id: id}} -> {:found, id}
      {:ok, nil} -> :not_found
      {:error, :not_found} -> :not_found
      {:error, _reason} -> :skip
    end
  end

  defp enrich(:tidal, %Artist{name: name}) do
    case Apis.tidal().search_artist(name) do
      {:ok, hits} -> find(hits, :tidal_id, :name, name)
      {:error, _reason} -> :skip
    end
  end

  defp enrich(:youtube_music, %Artist{name: name}) do
    case Apis.youtube().search_artist(name) do
      {:ok, hits} -> find(hits, :id, :title, name)
      {:error, _reason} -> :skip
    end
  end

  # First hit whose name is similar to the artist name and that carries an ID
  defp find(hits, id_key, name_key, name) do
    hits
    |> Enum.filter(&Enrichment.similar?(&1, name_key, name))
    |> Enum.find_value(:not_found, fn hit ->
      case Map.get(hit, id_key) do
        nil -> nil
        id -> {:found, id}
      end
    end)
  end
end
