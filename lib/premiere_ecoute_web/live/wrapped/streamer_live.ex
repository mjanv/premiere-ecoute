defmodule PremiereEcouteWeb.Wrapped.StreamerLive do
  @moduledoc """
  Year of a streamer's Premières Écoutes: wide pixel cards to go through one after the other, in the style of the pixel render of the viewer Wrapped.

  While it is tested, shown to admins and to the testers of the `:streamer_wrapped` flag only, not to the streamer as such. Built on each visit from the sessions of the year (`Wrapped.streamer_year/2`), and for a streamer who has one, from their Music Friday (`Wrapped.music_friday/2`). The cards are drawn on one canvas by the `WrappedStreamer` hook. The server sends the year as data, with covers served by the image proxy, plus the translated labels. A plain list of what the cards say is kept for screen readers.
  """

  use PremiereEcouteWeb, :live_view
  use Gettext, backend: PremiereEcoute.Gettext

  import PremiereEcouteWeb.Components.Images, only: [proxy_url: 1]
  import PremiereEcouteWeb.Components.PreviewPlayer
  import PremiereEcouteWeb.Wrapped.Stories, only: [month: 1]

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Wrapped

  # Played from the waiting card to check the sound before the year starts: a classic, which gives nothing away
  @sound_check %{artist: "Daft Punk", number: nil, name: "One More Time", deezer: "3135553"}

  @impl true
  def mount(%{"year" => year, "username" => username}, _session, socket) do
    with {year, ""} <- Integer.parse(year),
         true <- Wrapped.year?(year),
         %User{} = streamer <- Accounts.get_user_by_username(username),
         true <- allowed?(socket.assigns[:current_scope]) do
      data = Wrapped.streamer_year(streamer, year)
      friday = Wrapped.music_friday(streamer, year)

      {:ok,
       socket
       |> assign(page_title: gettext("%{name}'s Premières Écoutes %{year}", name: streamer.username, year: year))
       |> assign(
         year: year,
         streamer_id: streamer.id,
         data: data,
         friday: friday,
         playable: data |> playable() |> Map.merge(friday_playable(friday)) |> Map.put("sound-check", [@sound_check]),
         cards: cards(data, friday, Wrapped.avatar(streamer)),
         labels: labels()
       )}
    else
      _ -> {:ok, push_navigate(socket, to: ~p"/")}
    end
  end

  defp allowed?(%{user: %User{} = user}), do: Wrapped.streamer_year_visible?(user)
  defp allowed?(_scope), do: false

  # The waiting card comes before the first of the year: it is not part of the play
  @impl true
  def handle_event("card", %{"play" => play, "index" => index}, %{assigns: %{cards: [_waiting | cards]} = assigns} = socket)
      when is_integer(index) do
    attrs = %{kind: :streamer, year: assigns.year, render: :pixel, streamer_id: assigns.streamer_id}
    Wrapped.card_seen(assigns.current_scope.user, play, index - 1, Enum.map(cards, & &1.type), attrs)
    {:noreply, socket}
  end

  # A click on a cover or a title: what it plays is looked up then (preview URLs expire)
  def handle_event("listen", %{"key" => key}, socket),
    do: {:reply, %{tracks: Wrapped.listen(Map.get(socket.assigns.playable, key, []))}, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <div
      id="wrapped-streamer"
      class="wrapped-streamer"
      phx-hook="WrappedStreamer"
      phx-update="ignore"
      data-year={@year}
      data-locale={Gettext.get_locale(PremiereEcoute.Gettext)}
      data-autoplay={to_string(Wrapped.autoplay?())}
      data-cards={Jason.encode!(@cards)}
      data-labels={Jason.encode!(@labels)}
      data-friday={@friday && Jason.encode!(friday_tracks(@friday))}
    >
      <div class="wrapped-streamer-stage">
        <canvas data-screen aria-hidden="true"></canvas>
        <button type="button" class="wrapped-streamer-tap" data-step="-1" aria-label={gettext("Previous")}></button>
        <button type="button" class="wrapped-streamer-tap" data-step="1" aria-label={gettext("Next")}></button>
      </div>

      <div class="wrapped-streamer-waiting" data-waiting hidden>
        <button type="button" data-start>{gettext("Start")}</button>
        <button type="button" data-listen="sound-check">{gettext("Test the sound")}</button>
      </div>

      <.preview_player />

      <nav class="wrapped-streamer-controls">
        <button type="button" data-sharp aria-pressed="false" aria-label={gettext("Sharp covers")} title={gettext("Sharp covers")}>
          <.icon name="hero-photo" class="size-4" />
        </button>
        <button type="button" data-step="-1" aria-label={gettext("Previous")} title={gettext("Previous")}>
          <.icon name="hero-chevron-left" class="size-4" />
        </button>
        <span data-page></span>
        <button type="button" data-step="1" aria-label={gettext("Next")} title={gettext("Next")}>
          <.icon name="hero-chevron-right" class="size-4" />
        </button>
        <.link navigate={~p"/home"} aria-label={gettext("Close")} title={gettext("Close")}>
          <.icon name="hero-x-mark" class="size-4" />
        </.link>
      </nav>

      <ol class="sr-only">
        <li :for={line <- summary(@data) ++ friday_summary(@friday)}>{line}</li>
      </ol>
    </div>
    """
  end

  # The cards in play order, each with what it draws: covers through the image proxy, plurals and dates resolved here.
  # A list of the best counts down to its second place: the card after it reveals the first.
  defp cards(data, friday, avatar) do
    [
      %{type: :waiting, streamer: data.streamer},
      %{type: :hero, streamer: data.streamer, cover_url: proxy_url(avatar), figures: figures(data.totals)}
      | months(data) ++
          [
            data.attendance != [] && %{type: :attendance, sessions: Enum.map(data.attendance, &entry/1)},
            countdown(:albums, data.albums),
            data.albums != [] &&
              %{type: :album, session: entry(hd(data.albums)), hidden: true, steps: 2, autoplay: play_key(hd(data.albums))},
            data.versus.apart != [] && versus(data),
            data.runs != [] && %{type: :runs, runs: Enum.map(data.runs, &run/1)},
            data.top_track && top_track(data.top_track),
            countdown(:singles, data.singles),
            data.singles != [] && %{type: :single, session: entry(hd(data.singles))},
            data.totals.albums > 0 && %{type: :wall, covers: wall(data.sessions)}
          ] ++ friday_cards(friday) ++ [finale(data.year)]
    ]
    |> Enum.filter(& &1)
  end

  # The picks of the Fridays of the year: they have no score, the cards tell who came back and how often
  defp friday_cards(nil), do: []

  defp friday_cards(friday) do
    [
      %{type: :friday},
      %{type: :friday_year, figures: friday_figures(friday.totals)},
      %{type: :friday_regulars, artists: Enum.map(friday.regulars, &friday_artist/1)},
      %{type: :friday_little_known, artists: Enum.map(friday.little_known, &%{friday_artist(&1) | play: friday_artist_key(&1)})},
      %{type: :friday_extremes, tracks: Enum.map([friday.shortest, friday.longest], &friday_track/1)},
      %{type: :friday_wall}
    ]
  end

  defp friday_figures(totals) do
    [
      %{value: totals.tracks, label: ngettext("track", "tracks", totals.tracks)},
      %{value: totals.artists, label: ngettext("artist", "artists", totals.artists)},
      %{value: totals.hours, label: ngettext("hour of music", "hours of music", totals.hours)}
    ]
  end

  # An artist with their latest track, and where each of their tracks is in the year
  defp friday_artist(%{tracks: tracks} = artist) do
    latest = List.last(tracks)

    %{
      name: artist.name,
      count: artist.fridays,
      followers: artist.followers,
      cover_url: proxy_url(latest.cover_url),
      play: friday_key(latest),
      picks: Enum.map(tracks, & &1.index)
    }
  end

  defp friday_track(track) do
    track |> Map.take([:name, :artist, :seconds]) |> Map.merge(%{cover_url: proxy_url(track.cover_url), play: friday_key(track)})
  end

  # What several of these cards draw: every track of the year, the picture with all the covers, and the address of each cover,
  # for when it is shown large
  defp friday_tracks(friday) do
    %{
      sprite: Map.put(friday.sprite, :url, PremiereEcouteWeb.Endpoint.static_path(friday_picture(friday.year))),
      covers: Enum.map(friday.covers, &proxy_url/1),
      fridays: friday.fridays,
      tracks: Enum.map(friday.tracks, &Map.take(&1, [:cover, :friday, :name, :artist, :artists, :filters]))
    }
  end

  defp friday_picture(year), do: "/images/wrapped/music_friday_#{year}.webp"

  defp friday_playable(nil), do: %{}

  # A cover plays its track; a little known artist, all of theirs in the order of the year
  defp friday_playable(friday) do
    preview = &%{artist: &1.artist, number: nil, name: &1.name, deezer: &1.deezer}
    tracks = Map.new(friday.tracks, &{friday_key(&1), [preview.(&1)]})

    Enum.into(friday.little_known, tracks, &{friday_artist_key(&1), Enum.map(&1.tracks, preview)})
  end

  defp friday_key(%{index: index}), do: "friday-#{index}"

  defp friday_artist_key(%{tracks: [first | _]}), do: "friday-artist-#{first.index}"

  # One click for each place, from the last to the second
  defp countdown(type, sessions) when length(sessions) > 1,
    do: %{type: type, sessions: Enum.map(sessions, &entry/1), steps: length(sessions) - 1}

  defp countdown(_type, _sessions), do: nil

  defp versus(%{streamer: streamer, versus: %{apart: apart, together: together}}) do
    %{
      type: :versus,
      title: gettext("The chat against %{name}", name: streamer),
      apart: Enum.map(apart, &entry/1),
      together: together && entry(together)
    }
  end

  defp top_track(%{session: session, number: number, name: name, score: score}) do
    key = track_key(session, %{number: number})

    %{
      type: :track,
      session: entry(session),
      name: name,
      score: score,
      play: key,
      cover_url: proxy_url(session.cover_url),
      autoplay: key
    }
  end

  # The end, moved by its song: a few texts, see you next year, then where the chat finds their own Wrapped
  defp finale(year) do
    url = url(~p"/wrapped/#{year}")

    %{
      type: :finale,
      song: ~p"/wrapped/song.mp3",
      thanks: gettext("Thank you for %{year}", year: year),
      words: gettext("See you in %{year}", year: year + 1),
      teaser: gettext("And one last thing..."),
      lines: finale_lines(year, Wrapped.community_year(year)),
      url: url,
      address: String.replace(url, ~r{^https?://}, "")
    }
  end

  # Its texts, by the name of their cue in the song; the figures are those of the whole site
  defp finale_lines(year, community) do
    %{
      year: gettext("%{year} was a blast", year: year),
      hours: gettext("Hours of live listening to music"),
      sessions: ngettext("%{count} premiere ecoute", "%{count} premiere ecoutes", community.sessions),
      collections: ngettext("%{count} playlist", "%{count} playlists", community.collections),
      albums: ngettext("%{count} album", "%{count} albums", community.albums),
      artists: ngettext("%{count} artist", "%{count} artists", community.artists),
      numbers: gettext("But numbers are *numbers*"),
      support: gettext("Support the artists"),
      buy: gettext("Buy their albums"),
      concerts: gettext("Go to concerts")
    }
  end

  defp figures(totals) do
    hours = round(totals.minutes / 60)

    [
      %{value: totals.albums, label: ngettext("album", "albums", totals.albums)},
      %{value: hours, label: ngettext("hour live", "hours live", hours)},
      %{value: totals.votes, label: ngettext("vote", "votes", totals.votes)},
      %{value: totals.voters, label: ngettext("voter", "voters", totals.voters)}
    ]
  end

  # One card for each month with an album session, laid out as its calendar. Weekdays count from Monday.
  defp months(%{year: year, months: months}) do
    for %{albums: [_ | _] = albums} = month <- months do
      first = Date.new!(year, month.month, 1)
      count = albums |> Enum.uniq_by(& &1.id) |> length()

      %{
        type: :month,
        name: month(month.month),
        offset: Date.day_of_week(first) - 1,
        length: Date.days_in_month(first),
        albums: ngettext("%{count} album", "%{count} albums", count),
        sessions: days(albums),
        best: month.best && Map.put(entry(month.best), :day, month.best.date.day)
      }
    end
  end

  # The albums of each day of a month: one played twice that day is there once
  defp days(albums) do
    albums
    |> Enum.uniq_by(&{&1.date, &1.id})
    |> Enum.map(&%{day: &1.date.day, cover_url: proxy_url(&1.cover_url), play: play_key(&1)})
  end

  # Each album once, in the order of their first session
  defp wall(sessions) do
    sessions
    |> Enum.filter(&(&1.kind == :album))
    |> Enum.uniq_by(& &1.id)
    |> Enum.map(&%{cover_url: proxy_url(&1.cover_url), play: play_key(&1)})
  end

  # What a card shows of a session: the chat's score and the streamer's. The number of voters stays on the server.
  defp entry(session) do
    %{
      name: session.name,
      artist: session.artist,
      cover_url: proxy_url(session.cover_url),
      single: session.kind == :single,
      play: play_key(session),
      score: session.chat,
      streamer: session.streamer,
      date: date(session.date)
    }
  end

  # What can be listened to, by the key its cover or title is clicked with: the best tracks of an album,
  # a single, or one track of a best run
  defp playable(%{best_tracks: albums, sessions: sessions, runs: runs, top_track: top}) do
    singles =
      for %{kind: :single, artist: artist} = session <- sessions, is_binary(artist), into: %{} do
        {play_key(session), [%{artist: artist, number: nil, name: session.name}]}
      end

    tracks =
      for %{session: %{artist: artist} = session, tracks: tracks} <- runs, is_binary(artist), track <- tracks, into: %{} do
        {track_key(session, track), [%{artist: artist, number: track.number, name: track.name}]}
      end

    best =
      case top do
        %{session: %{artist: artist} = session} when is_binary(artist) ->
          %{track_key(session, top) => [%{artist: artist, number: top.number, name: top.name}]}

        _ ->
          %{}
      end

    albums |> Map.merge(singles) |> Map.merge(tracks) |> Map.merge(best)
  end

  defp play_key(%{kind: :album, id: {_, id}}), do: id
  defp play_key(%{kind: :single, id: {record, id}}), do: "single-#{record |> Module.split() |> List.last()}-#{id}"

  defp track_key(%{id: {_, album}}, %{number: number}), do: "track-#{album}-#{number}"

  # A best run: its album, as a card shows a session, and its tracks with the chat's scores
  defp run(%{session: session, tracks: tracks, average: average}) do
    tracks = Enum.map(tracks, &Map.put(&1, :play, track_key(session, &1)))
    Map.merge(entry(session), %{tracks: tracks, average: average})
  end

  defp labels do
    %{
      tagline: gettext("A year of Premières Écoutes"),
      favourite: gettext("Chat's favourite"),
      attendance: gettext("The most attended sessions"),
      album_of_year: gettext("Album of the year"),
      albums: gettext("The 10 best albums"),
      runs: gettext("The best runs"),
      single_of_year: gettext("Single of the year"),
      singles: gettext("The 10 best singles"),
      covers: gettext("Every cover, in order"),
      chat: gettext("The chat"),
      together: gettext("Most agreed"),
      apart: gettext("Least agreed"),
      track_of_year: gettext("Track of the year"),
      yours: gettext("Your own Wrapped"),
      friday: gettext("Friday is"),
      friday_year: gettext("The year, Friday by Friday"),
      friday_regulars: gettext("The regulars"),
      friday_little_known: gettext("Less known, often picked"),
      friday_extremes: gettext("From the shortest to the longest"),
      fridays: gettext("Fridays"),
      # A list, to keep their order
      friday_filters: [
        [:all, gettext("All")],
        [:smaller, gettext("Smaller artists")],
        [:regular, gettext("Regulars")],
        [:collab, gettext("Collabs")],
        [:us, gettext("USA")],
        [:fr, gettext("France")],
        [:gb, gettext("UK")],
        [:kr, gettext("Korea")]
      ],
      followers: gettext("Spotify followers")
    }
  end

  # What the cards say, in words
  defp summary(data) do
    [
      "#{gettext("A year of Premières Écoutes")}: #{data.streamer}, #{data.year}",
      gettext("The most attended sessions") <> ": " <> Enum.map_join(data.attendance, ", ", &named/1),
      gettext("The 10 best albums") <> ": " <> Enum.map_join(data.albums, ", ", &"#{named(&1)} #{score(&1.chat)}"),
      gettext("The best runs") <> ": " <> Enum.map_join(data.runs, ", ", &run_words/1),
      data.top_track && gettext("Track of the year") <> ": " <> "#{data.top_track.name} #{score(data.top_track.score)}",
      gettext("The 10 best singles") <> ": " <> Enum.map_join(data.singles, ", ", &"#{named(&1)} #{score(&1.chat)}")
    ]
    |> Enum.filter(& &1)
    |> Kernel.++(
      for month <- data.months, month.albums != [] do
        "#{month(month.month)}: #{Enum.map_join(month.albums, ", ", &named/1)}"
      end
    )
  end

  defp friday_summary(nil), do: []

  defp friday_summary(friday) do
    artists = fn list -> Enum.map_join(list, ", ", &"#{&1.name} (#{&1.fridays})") end

    [
      "Music Friday: " <> Enum.map_join(friday_figures(friday.totals), ", ", &"#{&1.value} #{&1.label}"),
      gettext("The regulars") <> ": " <> artists.(friday.regulars),
      gettext("Less known, often picked") <> ": " <> artists.(friday.little_known),
      gettext("From the shortest to the longest") <> ": " <> named(friday.shortest) <> ", " <> named(friday.longest)
    ]
  end

  defp run_words(%{session: session, tracks: tracks, average: average}),
    do: "#{named(session)}, #{Enum.map_join(tracks, " / ", & &1.name)} #{score(average)}"

  defp named(%{artist: artist, name: name}) when is_binary(artist), do: "#{name} — #{artist}"
  defp named(%{name: name}), do: name

  defp score(value), do: :erlang.float_to_binary(value / 1, decimals: 1)

  defp date(%Date{day: day, month: month}), do: "#{day} #{month(month)}"
end
