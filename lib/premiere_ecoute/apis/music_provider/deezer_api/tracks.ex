defmodule PremiereEcoute.Apis.MusicProvider.DeezerApi.Tracks do
  @moduledoc """
  Deezer tracks API.

  Fetches individual track data from Deezer API and parses into Track structs.
  """

  alias PremiereEcoute.Apis.MusicProvider.DeezerApi
  alias PremiereEcoute.Discography.Album.Track

  @doc """
  Fetches a Deezer track by ID.

  Retrieves track metadata from Deezer API. Parses response into a Track struct.
  """
  @spec get_track(String.t()) :: {:ok, Track.t()} | {:error, term()}
  def get_track(track_id) when is_binary(track_id) do
    DeezerApi.api()
    |> DeezerApi.get(url: "/track/#{track_id}")
    |> DeezerApi.handle(200, &parse_track/1)
  end

  @doc "Gives the 30 s preview of a track by its Deezer ID, or `nil` without one. Preview URLs are signed and expire: do not store them."
  @spec get_track_preview(String.t()) :: {:ok, String.t() | nil} | {:error, term()}
  def get_track_preview(track_id) when is_binary(track_id) do
    DeezerApi.api()
    |> DeezerApi.get(url: "/track/#{track_id}")
    |> DeezerApi.handle(200, fn
      %{"preview" => "http" <> _ = preview} -> preview
      _ -> nil
    end)
  end

  @spec parse_track(map()) :: Track.t()
  defp parse_track(data) do
    %Track{
      provider_ids: %{deezer: data["id"]},
      name: data["title"],
      track_number: data["track_position"] || 0,
      duration_ms: 1_000 * String.to_integer(data["duration"] || "0")
    }
  end
end
