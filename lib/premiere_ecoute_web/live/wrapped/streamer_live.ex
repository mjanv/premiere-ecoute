defmodule PremiereEcouteWeb.Wrapped.StreamerLive do
  @moduledoc """
  Year of a streamer's Premières Écoutes: wide pixel cards to go through one after the other, in the style of the pixel render of the viewer Wrapped.

  While it is tested, shown to admins and to the testers of the `:streamer_wrapped` flag only, not to the streamer as such. Built on each visit from the sessions of the year (`Wrapped.streamer_year/2`). The cards are drawn on one canvas by the `WrappedStreamer` hook. The server sends the year as data, with covers served by the image proxy, plus the translated labels. A plain list of what the cards say is kept for screen readers.
  """

  use PremiereEcouteWeb, :live_view
  use Gettext, backend: PremiereEcoute.Gettext

  import PremiereEcouteWeb.Components.Images, only: [proxy_url: 1]
  import PremiereEcouteWeb.Wrapped.Stories, only: [month: 1]

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Wrapped
  alias PremiereEcouteCore.FeatureFlag

  @impl true
  def mount(%{"year" => year, "username" => username}, _session, socket) do
    with {year, ""} <- Integer.parse(year),
         true <- Wrapped.year?(year),
         %User{} = streamer <- Accounts.get_user_by_username(username),
         true <- allowed?(socket.assigns[:current_scope]) do
      data = Wrapped.streamer_year(streamer, year)

      {:ok,
       socket
       |> assign(page_title: gettext("%{name}'s Premières Écoutes %{year}", name: streamer.username, year: year))
       |> assign(
         year: year,
         streamer_id: streamer.id,
         data: data,
         playable: playable(data),
         cards: cards(data, Wrapped.avatar(streamer)),
         labels: labels()
       )}
    else
      _ -> {:ok, push_navigate(socket, to: ~p"/")}
    end
  end

  # While it is tested: admins, and the testers of the `:streamer_wrapped` flag. Not the streamer as such.
  defp allowed?(%{user: %User{role: :admin}}), do: true
  defp allowed?(%{user: %User{} = user}), do: FeatureFlag.enabled?(:streamer_wrapped, for: user)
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
    >
      <div class="wrapped-streamer-stage">
        <canvas data-screen aria-hidden="true"></canvas>
        <button type="button" class="wrapped-streamer-tap" data-step="-1" aria-label={gettext("Previous")}></button>
        <button type="button" class="wrapped-streamer-tap" data-step="1" aria-label={gettext("Next")}></button>
      </div>

      <button type="button" class="wrapped-streamer-start" data-start hidden>{gettext("Start")}</button>

      <div class="wrapped-streamer-player" data-player hidden>
        <b data-number></b>
        <p aria-live="polite">
          <strong data-title></strong>
          <span data-artist></span>
        </p>
        <button type="button" data-skip="-1" aria-label={gettext("Previous track")} title={gettext("Previous track")}>
          <.icon name="hero-backward-solid" class="size-5" />
        </button>
        <button type="button" data-skip="1" aria-label={gettext("Next track")} title={gettext("Next track")}>
          <.icon name="hero-forward-solid" class="size-5" />
        </button>
        <button type="button" data-stop aria-label={gettext("Stop")} title={gettext("Stop")}>
          <.icon name="hero-stop-solid" class="size-5" />
        </button>
      </div>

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
        <li :for={line <- summary(@data)}>{line}</li>
      </ol>
    </div>
    """
  end

  # The cards in play order, each with what it draws: covers through the image proxy, plurals and dates resolved here.
  # A list of the best counts down to its second place: the card after it reveals the first.
  defp cards(data, avatar) do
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
            data.totals.albums > 0 && %{type: :wall, covers: wall(data.sessions)},
            finale(data.year)
          ]
    ]
    |> Enum.filter(& &1)
  end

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
      yours: gettext("Your own Wrapped")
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

  defp run_words(%{session: session, tracks: tracks, average: average}),
    do: "#{named(session)}, #{Enum.map_join(tracks, " / ", & &1.name)} #{score(average)}"

  defp named(%{artist: artist, name: name}) when is_binary(artist), do: "#{name} — #{artist}"
  defp named(%{name: name}), do: name

  defp score(value), do: :erlang.float_to_binary(value / 1, decimals: 1)

  defp date(%Date{day: day, month: month}), do: "#{day} #{month(month)}"
end
