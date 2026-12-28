defmodule PremiereEcoute.Wrapped.MusicFriday do
  @moduledoc """
  The tracks a streamer selected among the releases of each Friday of a year: nobody votes on them, so everything here comes from the selection itself.

  The selection of a year is a file, `priv/wrapped/music_friday_<year>.json`, built with its picture of every cover by `priv/scripts/build_music_friday.exs`. It belongs to the streamers whose Twitch identifier is in the `:streamers` option of this module's config (`:all` in development).
  """

  alias PremiereEcoute.Accounts.User

  # Artists shown as the most regular, and as the least known
  @regulars 8
  @little_known 6
  # Followers on Spotify, on the day of the export, below which an artist is little known
  @followers 50_000
  # Followers below which an artist is a smaller one, and Fridays from which they are a regular, for the filters
  @smaller 50_000
  @regular_from 3
  # Countries a track can be filtered by
  @countries %{"US" => :us, "FR" => :fr, "GB" => :gb, "KR" => :kr}
  # Known under another name: half of The Chemical Brothers
  @well_known ["Tom Rowlands"]

  @typedoc "What a track can be filtered by: a main artist with fewer than #{@smaller} followers, an artist picked on at least #{@regular_from} Fridays, several artists, or the country of its main artist."
  @type filter :: :smaller | :regular | :collab | :us | :fr | :gb | :kr

  @typedoc "A selected track. `index` is its place in the year; `friday` and `cover` are places in the lists of the year; `artists` are the same numbers from a track to another."
  @type track :: %{
          index: integer(),
          name: String.t(),
          artist: String.t(),
          friday: integer(),
          cover: integer(),
          cover_url: String.t(),
          seconds: integer(),
          deezer: String.t(),
          artists: [integer()],
          filters: [filter()]
        }

  @typedoc "An artist, on how many Fridays they were selected, and their tracks, the oldest first."
  @type artist :: %{name: String.t(), followers: integer(), fridays: integer(), tracks: [track()]}

  @type t :: %{
          year: integer(),
          sprite: %{tile: integer(), columns: integer()},
          covers: [String.t()],
          fridays: [Date.t()],
          tracks: [track()],
          totals: %{tracks: integer(), artists: integer(), hours: integer(), covers: integer()},
          regulars: [artist()],
          little_known: [artist()],
          shortest: track(),
          longest: track()
        }

  @doc "The Music Friday of a streamer over a year, or `nil` without one."
  @spec build(User.t(), integer()) :: t() | nil
  def build(%User{} = streamer, year) do
    with true <- streamer?(streamer),
         {:ok, content} <- File.read(Application.app_dir(:premiere_ecoute, "priv/wrapped/music_friday_#{year}.json")) do
      content |> Jason.decode!(keys: :atoms) |> summarize(year)
    else
      _ -> nil
    end
  end

  defp streamer?(%User{twitch: twitch}) do
    case Application.get_env(:premiere_ecoute, __MODULE__, [])[:streamers] do
      :all -> true
      ids when is_list(ids) -> match?(%{user_id: _}, twitch) and twitch.user_id in ids
      _ -> false
    end
  end

  defp summarize(data, year) do
    names = data.artists |> Enum.with_index() |> Map.new(fn {artist, index} -> {index, artist} end)
    covers = data.covers |> Enum.with_index() |> Map.new(fn {url, index} -> {index, url} end)

    selected =
      for {track, index} <- Enum.with_index(data.tracks) do
        artist = Enum.map_join(track.artists, ", ", &names[&1].name)

        {track.artists,
         track |> Map.merge(%{index: index, artist: artist, cover_url: covers[track.cover]}) |> Map.delete(:artists)}
      end

    fridays = fridays(selected)
    selected = Enum.map(selected, fn {artists, track} -> {artists, filtered(track, artists, names, fridays)} end)
    tracks = Enum.map(selected, &elem(&1, 1))
    artists = artists(selected, names)

    %{
      year: year,
      sprite: data.sprite,
      covers: data.covers,
      fridays: Enum.map(data.fridays, &Date.from_iso8601!/1),
      tracks: tracks,
      totals: %{
        tracks: length(tracks),
        artists: length(artists),
        hours: round(Enum.sum_by(tracks, & &1.seconds) / 3600),
        covers: map_size(covers)
      },
      regulars: artists |> Enum.sort_by(&{-&1.fridays, -&1.followers}) |> Enum.take(@regulars),
      little_known:
        artists
        |> Enum.filter(&(&1.followers < @followers and &1.name not in @well_known))
        |> Enum.sort_by(&{-&1.fridays, &1.followers})
        |> Enum.take(@little_known),
      shortest: Enum.min_by(tracks, & &1.seconds),
      longest: Enum.max_by(tracks, & &1.seconds)
    }
  end

  # On how many Fridays each artist was picked
  defp fridays(selected) do
    selected
    |> Enum.flat_map(fn {artists, track} -> Enum.map(artists, &{&1, track.friday}) end)
    |> Enum.uniq()
    |> Enum.frequencies_by(&elem(&1, 0))
  end

  # The artists of a track and the filters it answers to. A channel or a label is not one of its artists.
  defp filtered(track, indexes, names, fridays) do
    artists = Enum.filter(indexes, &names[&1].artist)

    filters =
      [
        smaller: match?([_ | _], artists) and names[hd(artists)].followers < @smaller,
        regular: Enum.any?(artists, &(fridays[&1] >= @regular_from)),
        collab: length(artists) > 1
      ]
      |> Enum.filter(&elem(&1, 1))
      |> Keyword.keys()

    country = List.first(artists) && names[hd(artists)].country

    Map.merge(track, %{artists: artists, filters: filters ++ List.wrap(@countries[country])})
  end

  # Every artist, featured ones included, without the channels and labels the file tells apart
  defp artists(selected, names) do
    selected
    |> Enum.flat_map(fn {artists, track} -> Enum.map(artists, &{&1, track}) end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.filter(fn {index, _tracks} -> names[index].artist end)
    |> Enum.map(fn {index, tracks} ->
      %{
        name: names[index].name,
        followers: names[index].followers,
        fridays: tracks |> Enum.uniq_by(& &1.friday) |> length(),
        tracks: tracks
      }
    end)
  end
end
