defmodule PremiereEcoute.Radio.Workers.LinkProviderTrack do
  @moduledoc """
  Oban worker that resolves missing provider IDs for radio tracks.

  Given a radio track with at least one known provider ID (e.g. Spotify), fetches track metadata and searches the other provider (e.g. Deezer) to find the equivalent track ID. Updates the radio track's provider_ids map.

  Search hits are validated before being stored: the title must be similar to the radio track name (Jaro filter) and, when both durations are known, within 5 seconds. Hits without an ID for the target provider are ignored. Search results carry no artist, so the artist is only part of the query.
  """

  use PremiereEcouteCore.Worker, queue: :radio, max_attempts: 3

  require Logger

  alias PremiereEcoute.Apis
  alias PremiereEcoute.Radio
  alias PremiereEcouteCore.Search

  @providers [:spotify, :deezer]
  @duration_tolerance_ms 5_000

  @impl true
  def perform(%Oban.Job{args: %{"radio_track_id" => id, "provider" => provider}}) do
    case Radio.get_track(id) do
      nil ->
        Logger.warning("[#{__MODULE__}] radio track #{id} not found")
        :ok

      track ->
        @providers
        |> Enum.reject(fn p -> p == String.to_atom(provider) or p in Map.keys(track.provider_ids) end)
        |> Enum.reduce_while(:ok, fn target, :ok -> resolve(track, target) end)
    end
  end

  defp resolve(track, target) do
    with {:ok, results} <- Apis.provider(target).search_tracks(query: "#{track.artist} #{track.name}"),
         id when not is_nil(id) <- find_match(track, results, target),
         {:ok, _} <- Radio.add_provider(track, %{target => id}) do
      {:cont, :ok}
    else
      nil ->
        Logger.debug("[#{__MODULE__}] no #{target} match for track #{track.id}")
        {:cont, :ok}

      {:error, reason} ->
        Logger.warning("[#{__MODULE__}] failed to resolve #{target} ID for track #{track.id}: #{inspect(reason)}")
        {:halt, {:error, reason}}
    end
  end

  # First result with a similar title, a close duration and an ID for the target provider
  defp find_match(track, results, target) do
    results
    |> Search.filter(track.name, [:name])
    |> Enum.filter(&close_duration?(&1, track))
    |> Enum.find_value(fn result -> Map.get(result.provider_ids, target) end)
  end

  defp close_duration?(%{duration_ms: a}, %{duration_ms: b}) when is_integer(a) and is_integer(b) and a > 0 and b > 0,
    do: abs(a - b) <= @duration_tolerance_ms

  defp close_duration?(_result, _track), do: true
end
