defmodule PremiereEcoute.Apis.MusicProvider.SpotifyApi.Albums do
  @moduledoc """
  Spotify albums API.

  Fetches album data with tracks from Spotify API and parses into Album aggregates.
  """

  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi.Parser
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Album.Track

  @tracks_limit 50

  @doc """
  Fetches a Spotify album by ID.

  Retrieves album metadata and tracks from Spotify API. Spotify embeds at most 50 tracks in the album response, so the
  remaining pages are fetched from the album tracks endpoint. Parses response into Album aggregate with associated tracks.
  """
  @spec get_album(String.t()) :: {:ok, Album.t()} | {:error, term()}
  def get_album(album_id) when is_binary(album_id) do
    with {:ok, album} <-
           SpotifyApi.api()
           |> SpotifyApi.get(url: "/albums/#{album_id}")
           |> SpotifyApi.handle(200, &parse_album_with_tracks/1),
         {:ok, remaining} <- fetch_remaining_tracks(album_id, album.total_tracks, length(album.tracks)) do
      tracks = album.tracks ++ remaining
      {:ok, %{album | tracks: tracks, explicit: Enum.any?(tracks, & &1.explicit)}}
    end
  end

  defp fetch_remaining_tracks(album_id, total, fetched) when is_integer(total) and total > fetched do
    Enum.reduce_while(Enum.take_every(fetched..(total - 1)//1, @tracks_limit), {:ok, []}, fn offset, {:ok, acc} ->
      case fetch_tracks_page(album_id, offset) do
        {:ok, tracks} -> {:cont, {:ok, acc ++ tracks}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp fetch_remaining_tracks(_album_id, _total, _fetched), do: {:ok, []}

  defp fetch_tracks_page(album_id, offset) do
    SpotifyApi.api()
    |> SpotifyApi.get(url: "/albums/#{album_id}/tracks", params: [limit: @tracks_limit, offset: offset])
    |> SpotifyApi.handle(200, fn %{"items" => items} -> Enum.map(items, &parse_track/1) end)
  end

  @doc """
  Parses Spotify API album response into Album aggregate.

  Extracts album metadata (ID, name, artist, release date, cover) and maps tracks array into Track structs with album association.
  """
  @spec parse_album_with_tracks(map()) :: Album.t()
  def parse_album_with_tracks(data) do
    tracks = Enum.map(data["tracks"]["items"], &parse_track/1)

    %Album{
      provider_ids: %{spotify: data["id"]},
      name: data["name"],
      artists: Parser.parse_artists(data["artists"]),
      release_date: Parser.parse_release_date(data["release_date"]),
      cover_url: Parser.parse_album_cover_url(data["images"]),
      total_tracks: data["total_tracks"],
      explicit: Enum.any?(tracks, & &1.explicit),
      tracks: tracks
    }
  end

  defp parse_track(track) do
    %Track{
      provider_ids: %{spotify: track["id"]},
      name: track["name"],
      track_number: track["track_number"] || 0,
      duration_ms: track["duration_ms"] || 0,
      explicit: track["explicit"] || false
    }
  end
end
