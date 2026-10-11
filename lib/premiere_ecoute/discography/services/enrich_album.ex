defmodule PremiereEcoute.Discography.Services.EnrichAlbum do
  @moduledoc """
  Enriches an album record with external links and provider IDs from third-party sources.

  Each source is fetched independently. Provider IDs are only filled when the key is absent or nil: a stored ID is never overwritten, neither by another ID nor by nil. A failed lookup (`{:error, _}`) is skipped and leaves the stored value untouched, while an empty answer records nil for an absent key. Search hits are validated on title (and artist when available) with a Jaro similarity filter. External links are refreshed when a new one is found and never erased.

  All sources are still queried on every run, so that missing keys can be repaired.

  The album's primary artist name (from `album.artist`) is used alongside the album title
  for all lookups to improve accuracy.
  """

  alias PremiereEcoute.Apis
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Services.Enrichment
  alias PremiereEcoute.Discography.Supervisor

  @doc """
  Enriches an album with all available external data.

  Runs each enrichment source independently. Returns `{:ok, album}` with the
  final state of the album after all sources have been attempted.
  """
  @spec enrich_album(Album.t()) :: {:ok, Album.t()} | {:error, term()}
  def enrich_album(%Album{} = album) do
    external_links =
      [:wikipedia]
      |> Supervisor.async(fn k -> {k, enrich(k, album)} end)
      |> Enum.into(%{})
      |> then(&Enrichment.merge_links(album.external_links, &1))

    provider_ids =
      [:spotify, :deezer, :tidal]
      |> Supervisor.async(fn k -> {k, enrich(k, album)} end)
      |> Enum.into(%{})
      |> then(&Enrichment.merge_ids(album.provider_ids, &1))

    Album.update(album, %{external_links: external_links, provider_ids: provider_ids})
  end

  defp enrich(:wikipedia, %Album{name: name} = album) do
    case Apis.wikipedia().search(artist: artist_name(album), album: name) do
      {:ok, [%{url: url} | _]} -> {:found, url}
      {:ok, []} -> :not_found
      {:error, _reason} -> :skip
    end
  end

  defp enrich(:deezer, %Album{name: name} = album) do
    case Apis.deezer().search_album(name, artist_name(album)) do
      {:ok, hits} -> find(hits, &Map.get(&1, :deezer_id), name)
      {:error, _reason} -> :skip
    end
  end

  defp enrich(:spotify, %Album{name: name} = album) do
    artist = artist_name(album)

    case Apis.spotify().search_albums("#{name} #{artist}") do
      {:ok, hits} ->
        hits
        |> Enum.filter(&same_artist?(&1, artist))
        |> find(&get_in(&1.provider_ids, [:spotify]), name)

      {:error, _reason} ->
        :skip
    end
  end

  defp enrich(:tidal, %Album{name: name} = album) do
    case Apis.tidal().search_album(name, artist_name(album)) do
      {:ok, hits} -> find(hits, &Map.get(&1, :tidal_id), name)
      {:error, _reason} -> :skip
    end
  end

  # First hit whose title is similar to the album name and that carries an ID
  defp find(hits, id_fun, name) do
    hits
    |> Enum.filter(&Enrichment.similar?(&1, :name, name))
    |> Enum.find_value(:not_found, fn hit ->
      case id_fun.(hit) do
        nil -> nil
        id -> {:found, id}
      end
    end)
  end

  # A hit without artists cannot be checked and is accepted
  defp same_artist?(%Album{artists: [_ | _] = artists}, artist) do
    Enum.any?(artists, &Enrichment.similar?(&1, :name, artist))
  end

  defp same_artist?(_hit, _artist), do: true

  # Returns the primary artist name string, or empty string if not set
  defp artist_name(%Album{artist: %{name: name}}) when is_binary(name), do: name
  defp artist_name(%Album{artist: name}) when is_binary(name), do: name
  defp artist_name(_), do: ""
end
