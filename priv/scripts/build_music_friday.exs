# Builds what the Music Friday cards of the streamer retrospective need, from an export of the playlists of a year:
#
#   mix run --no-start priv/scripts/build_music_friday.exs data/flonflon-music-friday-2026/all-v2.json 2026
#
# It writes `priv/wrapped/music_friday_<year>.json` (fridays, artists, covers and tracks) and
# `priv/static/images/wrapped/music_friday_<year>.webp`, every cover on one picture, which needs ffmpeg.

{:ok, _} = Application.ensure_all_started(:req)

[source, year] = System.argv()
tile = 48

# The Friday a track came out for: added on the eve, it is for the next day; later in the week, for the one before
friday = fn added_at ->
  date = added_at |> String.slice(0, 10) |> Date.from_iso8601!()

  case Date.day_of_week(date) do
    4 -> Date.add(date, 1)
    day -> Date.add(date, -Integer.mod(day - 5, 7))
  end
end

items =
  source
  |> File.read!()
  |> Jason.decode!()
  |> Map.fetch!("items")
  |> Enum.map(&Map.put(&1["item"], "friday", friday.(&1["added_at"])))
  |> Enum.sort_by(&Date.to_gregorian_days(&1["friday"]))

picture = fn item, width ->
  Enum.find(item["album"]["images"], List.last(item["album"]["images"]), &(&1["width"] == width))["url"]
end

fridays = items |> Enum.map(& &1["friday"]) |> Enum.uniq()
artists = items |> Enum.flat_map(& &1["artists"]) |> Enum.uniq_by(& &1["id"])
covers = Enum.uniq_by(items, & &1["album"]["id"])
index = fn list, key -> list |> Enum.with_index() |> Map.new(fn {item, i} -> {key.(item), i} end) end

friday_index = index.(fridays, & &1)
artist_index = index.(artists, & &1["id"])
cover_index = index.(covers, & &1["album"]["id"])
columns = covers |> length() |> :math.sqrt() |> ceil()

data = %{
  sprite: %{tile: tile, columns: columns},
  fridays: fridays,
  artists:
    Enum.map(artists, fn artist ->
      # A channel or a label the export says is not an artist
      %{
        name: artist["name"],
        followers: artist["followers"]["total"],
        artist: artist["is_artist"] != false,
        country: artist["country"]
      }
    end),
  covers: Enum.map(covers, &picture.(&1, 300)),
  tracks:
    Enum.map(items, fn item ->
      %{
        name: item["name"],
        artists: Enum.map(item["artists"], &artist_index[&1["id"]]),
        friday: friday_index[item["friday"]],
        cover: cover_index[item["album"]["id"]],
        seconds: div(item["duration_ms"], 1000),
        deezer: to_string(item["deezer"]["id"])
      }
    end)
}

File.write!("priv/wrapped/music_friday_#{year}.json", Jason.encode!(data))

dir = Path.join(System.tmp_dir!(), "music_friday_#{System.unique_integer([:positive])}")
File.mkdir_p!(dir)

covers
|> Enum.with_index()
|> Task.async_stream(
  fn {item, i} ->
    %{status: 200, body: body} = Req.get!(picture.(item, 64))
    File.write!(Path.join(dir, String.pad_leading("#{i}", 4, "0") <> ".jpg"), body)
  end,
  max_concurrency: 8,
  timeout: 60_000
)
|> Stream.run()

ffmpeg = fn args -> {_, 0} = System.cmd("ffmpeg", ["-y", "-loglevel", "error" | args]) end

# Brought to one size and one format first: a mosaic starts over each time the format of its pictures changes
ffmpeg.(
  ~w(-i #{dir}/%04d.jpg -vf scale=#{tile}:#{tile}:flags=lanczos,format=rgb24 -fps_mode passthrough -f rawvideo #{dir}/covers.rgb)
)

ffmpeg.(
  ~w(-f rawvideo -pixel_format rgb24 -video_size #{tile}x#{tile} -i #{dir}/covers.rgb -vf tile=#{columns}x#{columns}) ++
    ~w(-frames:v 1 -c:v libwebp -quality 72 priv/static/images/wrapped/music_friday_#{year}.webp)
)

File.rm_rf!(dir)
IO.puts("#{length(items)} tracks, #{length(covers)} covers, #{length(fridays)} fridays")
