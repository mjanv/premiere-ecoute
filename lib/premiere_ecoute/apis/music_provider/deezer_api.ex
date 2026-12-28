defmodule PremiereEcoute.Apis.MusicProvider.DeezerApi do
  @moduledoc """
  Deezer API client.

  Provides access to Deezer Web API for fetching playlist data. No authentication required as the Deezer API is public.
  The number of requests per second is limited to 50 requests / 5 seconds.
  """

  use PremiereEcouteCore.Api,
    api: :deezer,
    behaviours: [
      PremiereEcoute.Apis.MusicProvider.Albums,
      PremiereEcoute.Apis.MusicProvider.Playlists,
      PremiereEcoute.Apis.MusicProvider.Search
    ]

  defmodule Behaviour do
    @moduledoc "Deezer API Behaviour"

    @callback search_artist(name :: String.t()) :: {:ok, [map()]} | {:error, term()}
    @callback search_album(title :: String.t(), artist :: String.t()) :: {:ok, [map()]} | {:error, term()}
    @callback get_artist(artist_id :: String.t()) :: {:ok, map()} | {:error, term()}
    @callback get_artist_albums(artist_id :: String.t()) :: {:ok, [map()]} | {:error, term()}
    @callback get_track_preview(track_id :: String.t()) :: {:ok, String.t() | nil} | {:error, term()}
    @callback get_track_preview(artist :: String.t(), title :: String.t()) :: {:ok, String.t() | nil} | {:error, term()}

    @callback placeholder() :: any()
    @optional_callbacks placeholder: 0
  end

  @doc """
  Creates a Req client for Deezer API.

  Configures base URL and headers. No authentication required as Deezer API is public.
  """
  @spec api :: Req.Request.t()
  def api do
    [
      base_url: url(:api),
      headers: [{"Content-Type", "application/json"}]
    ]
    |> new()
  end

  @doc """
  Returns empty client credentials.

  Deezer API is public and requires no authentication, so this returns empty credentials for compatibility with the API base module.
  """
  @spec client_credentials() :: {:ok, map()}
  def client_credentials, do: {:ok, %{"access_token" => "", "expires_in" => 0}}

  # Albums
  defdelegate get_album(album_id), to: __MODULE__.Albums
  defdelegate get_track(track_id), to: __MODULE__.Tracks
  defdelegate get_track_preview(track_id), to: __MODULE__.Tracks

  # Artists
  defdelegate search_artist(name), to: __MODULE__.Artists
  defdelegate search_album(title, artist), to: __MODULE__.Artists
  defdelegate get_artist(artist_id), to: __MODULE__.Artists
  defdelegate get_artist_albums(artist_id), to: __MODULE__.Artists

  # Playlists
  defdelegate get_playlist(playlist_id), to: __MODULE__.Playlists

  # Search
  defdelegate search_tracks(query), to: __MODULE__.Search
  defdelegate get_track_preview(artist, title), to: __MODULE__.Search
end
