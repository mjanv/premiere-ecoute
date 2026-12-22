defmodule PremiereEcoute.Wrapped.Services.ResolvePreviews do
  @moduledoc """
  Resolves the 30 s previews played behind each card.

  Preview URLs are signed and expire, so they are resolved when the page is opened and never stored.
  """

  alias PremiereEcoute.Apis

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

  @doc "Gives the tracks a viewer asked to hear their preview URL, in order, whether or not sound plays behind the cards; a track without preview is left out."
  @spec listen([%{:artist => String.t(), :name => String.t(), optional(atom()) => any()}]) :: [map()]
  def listen(tracks) do
    urls = tracks |> Enum.map(&%{"artist" => &1.artist, "name" => &1.name}) |> lookup()

    for {track, url} <- Enum.zip(tracks, urls), url, do: Map.put(track, :url, url)
  end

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
  defp preview(%{"artist" => artist, "name" => name}) do
    case Apis.deezer().get_track_preview(artist, name) do
      {:ok, url} -> url
      _ -> nil
    end
  rescue
    _ -> nil
  catch
    :exit, _ -> nil
  end

  defp preview(_track), do: nil

  defp sound?, do: Application.get_env(:premiere_ecoute, PremiereEcoute.Wrapped, [])[:sound] || false
end
