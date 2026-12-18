defmodule PremiereEcouteWeb.Wrapped.StreamerLive do
  @moduledoc """
  Year of a streamer's Premières Écoutes: wide pixel cards to go through one after the other, in the style of the pixel render of the viewer Wrapped.

  Shown to the streamer themselves and to admins, and built on each visit from the sessions of the year (`Wrapped.streamer_year/2`). The cards are drawn on one canvas by the `WrappedStreamer` hook. The server sends the year as data, with covers served by the image proxy, plus the translated labels. A plain list of what the cards say is kept for screen readers.
  """

  use PremiereEcouteWeb, :live_view
  use Gettext, backend: PremiereEcoute.Gettext

  import PremiereEcouteWeb.Components.Images, only: [proxy_url: 1]
  import PremiereEcouteWeb.Wrapped.Stories, only: [month: 1]

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Wrapped

  # Covers shown in the mosaic of a month: the busiest month in production so far had 12 album sessions
  @mosaic 12

  @impl true
  def mount(%{"year" => year, "username" => username}, _session, socket) do
    with {year, ""} <- Integer.parse(year),
         true <- Wrapped.year?(year),
         %User{} = streamer <- Accounts.get_user_by_username(username),
         true <- allowed?(socket.assigns[:current_scope], streamer) do
      data = Wrapped.streamer_year(streamer, year)

      {:ok,
       socket
       |> assign(page_title: gettext("%{name}'s Premières Écoutes %{year}", name: streamer.username, year: year))
       |> assign(year: year, data: data, cards: cards(data), labels: labels())}
    else
      _ -> {:ok, push_navigate(socket, to: ~p"/")}
    end
  end

  defp allowed?(%{user: %User{role: :admin}}, _streamer), do: true
  defp allowed?(%{user: %User{id: id}}, %User{id: id}), do: true
  defp allowed?(_scope, _streamer), do: false

  @impl true
  def render(assigns) do
    ~H"""
    <div
      id="wrapped-streamer"
      class="wrapped-streamer"
      phx-hook="WrappedStreamer"
      phx-update="ignore"
      data-year={@year}
      data-autoplay={to_string(Wrapped.autoplay?())}
      data-cards={Jason.encode!(@cards)}
      data-labels={Jason.encode!(@labels)}
    >
      <div class="wrapped-streamer-stage">
        <canvas data-screen aria-hidden="true"></canvas>
        <button type="button" class="wrapped-streamer-tap" data-step="-1" aria-label={gettext("Previous")}></button>
        <button type="button" class="wrapped-streamer-tap" data-step="1" aria-label={gettext("Next")}></button>
      </div>

      <nav class="wrapped-streamer-controls">
        <button type="button" data-step="-1">{gettext("Previous")}</button>
        <span data-page></span>
        <button type="button" data-step="1">{gettext("Next")}</button>
        <.link navigate={~p"/home"}>{gettext("Close")}</.link>
      </nav>

      <ol class="sr-only">
        <li :for={line <- summary(@data)}>{line}</li>
      </ol>
    </div>
    """
  end

  # The cards in play order, each with what it draws: covers through the image proxy, plurals and dates resolved here
  defp cards(data) do
    [
      %{type: :hero, streamer: data.streamer, figures: figures(data.totals)}
      | quarters(data.months) ++
          [
            data.attendance != [] && %{type: :attendance, sessions: Enum.map(data.attendance, &entry/1)},
            data.albums != [] && %{type: :album, session: entry(hd(data.albums))},
            length(data.albums) > 1 && %{type: :albums, sessions: Enum.map(data.albums, &entry/1)},
            data.runs != [] && %{type: :runs, runs: Enum.map(data.runs, &run/1)},
            data.singles != [] && %{type: :single, session: entry(hd(data.singles))},
            length(data.singles) > 1 && %{type: :singles, sessions: Enum.map(data.singles, &entry/1)},
            data.sessions != [] && %{type: :wall, covers: wall(data.sessions)}
          ]
    ]
    |> Enum.filter(& &1)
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

  # The months three by three, leaving out the quarters without any session
  defp quarters(months) do
    months
    |> Enum.chunk_every(3)
    |> Enum.reject(fn quarter -> Enum.all?(quarter, &(&1.albums == [])) end)
    |> Enum.map(fn quarter ->
      %{
        type: :quarter,
        months:
          Enum.map(quarter, fn month ->
            %{
              name: month(month.month),
              count: length(month.albums),
              covers: month.albums |> Enum.take(@mosaic) |> Enum.map(&proxy_url(&1.cover_url)),
              best: month.best && entry(month.best)
            }
          end)
      }
    end)
  end

  # Each album and single once, in the order of their first session
  defp wall(sessions) do
    sessions
    |> Enum.uniq_by(&{&1.kind, &1.id})
    |> Enum.map(&%{cover_url: proxy_url(&1.cover_url), single: &1.kind == :single})
  end

  # What a card shows of a session: the chat's score and the streamer's. The number of voters stays on the server.
  defp entry(session) do
    %{
      name: session.name,
      artist: session.artist,
      cover_url: proxy_url(session.cover_url),
      single: session.kind == :single,
      score: session.chat,
      streamer: session.streamer,
      date: date(session.date)
    }
  end

  # A best run: its album, as a card shows a session, and its tracks with the chat's scores
  defp run(%{session: session, tracks: tracks, average: average}),
    do: Map.merge(entry(session), %{tracks: tracks, average: average})

  defp labels do
    %{
      tagline: gettext("A year of Premières Écoutes"),
      favourite: gettext("Chat's favourite"),
      no_session: gettext("No session"),
      attendance: gettext("The most attended sessions"),
      album_of_year: gettext("Album of the year"),
      albums: gettext("The 10 best albums"),
      runs: gettext("The best runs"),
      single_of_year: gettext("Single of the year"),
      singles: gettext("The 10 best singles"),
      covers: gettext("Every cover, in order"),
      chat: gettext("The chat")
    }
  end

  # What the cards say, in words
  defp summary(data) do
    [
      "#{gettext("A year of Premières Écoutes")}: #{data.streamer}, #{data.year}",
      gettext("The most attended sessions") <> ": " <> Enum.map_join(data.attendance, ", ", &named/1),
      gettext("The 10 best albums") <> ": " <> Enum.map_join(data.albums, ", ", &"#{named(&1)} #{score(&1.chat)}"),
      gettext("The best runs") <> ": " <> Enum.map_join(data.runs, ", ", &run_words/1),
      gettext("The 10 best singles") <> ": " <> Enum.map_join(data.singles, ", ", &"#{named(&1)} #{score(&1.chat)}")
    ] ++
      for month <- data.months, month.albums != [] do
        "#{month(month.month)}: #{Enum.map_join(month.albums, ", ", &named/1)}"
      end
  end

  defp run_words(%{session: session, tracks: tracks, average: average}),
    do: "#{named(session)}, #{Enum.map_join(tracks, " / ", & &1.name)} #{score(average)}"

  defp named(%{artist: artist, name: name}) when is_binary(artist), do: "#{name} — #{artist}"
  defp named(%{name: name}), do: name

  defp score(value), do: :erlang.float_to_binary(value / 1, decimals: 1)

  defp date(%Date{day: day, month: month}), do: "#{day} #{month(month)}"
end
