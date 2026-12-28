defmodule PremiereEcoute.Wrapped.Services.ResolvePreviews do
  @moduledoc """
  Resolves the 30 s previews played behind each card.

  Preview URLs are signed and expire, so they are resolved when the page is opened and never stored.
  """

  alias PremiereEcoute.Apis
  alias PremiereEcoute.Discography
  alias PremiereEcoute.Discography.Album
  alias PremiereEcouteCore.Cache

  @opening_tracks 3
  # Well under the 15 minutes a preview URL lasts, for the tracks to play until their end
  @album_ttl to_timeout(minute: 5)

  @doc "Lists the preview URLs of each card, in card order and in the order of its tracks; a track without preview is left out. Every list is empty when sound is disabled."
  @spec previews([map()]) :: [[String.t()]]
  def previews(cards) do
    tracks = Enum.map(cards, &tracks/1)

    if sound?() do
      # Every track of every card at once, then back to its card
      urls = tracks |> List.flatten() |> lookup()

      tracks
      |> Enum.map_reduce(urls, &Enum.split(&2, length(&1)))
      |> elem(0)
      |> Enum.map(&Enum.reject(&1, fn url -> is_nil(url) end))
    else
      Enum.map(tracks, fn _ -> [] end)
    end
  end

  @doc "Gives the tracks a viewer asked to hear their preview URL, in order, whether or not sound plays behind the cards; a track without preview is left out. A track with its `deezer` ID is looked up by it, the others by name."
  @spec listen([%{:artist => String.t(), :name => String.t(), optional(atom()) => any()}]) :: [map()]
  def listen(tracks) do
    urls = tracks |> Enum.map(&wanted/1) |> lookup()

    for {track, url} <- Enum.zip(tracks, urls), url, do: Map.put(track, :url, url)
  end

  defp wanted(%{deezer: id}), do: %{"deezer" => id}
  defp wanted(track), do: %{"artist" => track.artist, "name" => track.name}

  @doc "Gives the opening tracks of an album with their preview URL, as `listen/1` does. Kept a few minutes, since visitors who are not logged in can ask for them."
  @spec listen_album(integer()) :: [map()]
  def listen_album(id) do
    case Cache.get(:previews, id) do
      {:ok, tracks} when is_list(tracks) ->
        tracks

      _ ->
        tracks = id |> Discography.get_album() |> opening_tracks() |> listen()
        Cache.put(:previews, id, tracks, expire: @album_ttl)
        tracks
    end
  end

  defp opening_tracks(%Album{artists: [%{name: artist} | _], tracks: tracks}) do
    tracks
    |> Enum.sort_by(& &1.track_number)
    |> Enum.take(@opening_tracks)
    |> Enum.map(&%{artist: artist, number: &1.track_number, name: &1.name})
  end

  defp opening_tracks(_album), do: []

  # One URL or nil for each track, in order
  defp lookup(tracks) do
    tracks
    |> Task.async_stream(&preview/1, timeout: 5_000, on_timeout: :kill_task)
    |> Enum.map(fn
      {:ok, url} -> url
      _ -> nil
    end)
  end

  defp tracks(%{"previews" => tracks}) when is_list(tracks), do: tracks
  defp tracks(_card), do: []

  # Sound is optional: a failing lookup must never take the page down with it
  defp preview(track) do
    case find(track) do
      {:ok, url} -> url
      _ -> nil
    end
  rescue
    _ -> nil
  catch
    :exit, _ -> nil
  end

  defp find(%{"deezer" => id}), do: Apis.deezer().get_track_preview(id)
  defp find(%{"artist" => artist, "name" => name}), do: Apis.deezer().get_track_preview(artist, name)
  defp find(_track), do: nil

  defp sound?, do: Application.get_env(:premiere_ecoute, PremiereEcoute.Wrapped, [])[:sound] || false
end
