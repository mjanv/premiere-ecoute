defmodule PremiereEcoute.Wrapped.StreamerYear do
  @moduledoc """
  The year of a streamer's Premières Écoutes: their album sessions month by month, the sessions the chat came to most, the albums and singles the chat rated best, and every cover.

  Computed on demand from the album and single sessions started during the year and their reports: nothing is stored. An album of a few tracks is a single published as an album and counts as a single (`PremiereEcoute.Wrapped.Listens.single?/1`). Scores are on /10 (`PremiereEcoute.Wrapped.Scale`) and `nil` on a text scale, outside 0 to 10, or without votes. A report gives an average of 0 to whoever did not vote, so the votes are counted from the votes themselves: without the chat's votes, a session has no chat score, and without the streamer's, no streamer score.
  """

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Single
  alias PremiereEcoute.Sessions
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Wrapped.Listens
  alias PremiereEcoute.Wrapped.Run
  alias PremiereEcoute.Wrapped.Scale

  @typedoc "One session: of an album or of a single."
  @type session :: %{
          id: {module(), integer()},
          kind: :album | :single,
          name: String.t(),
          artist: String.t() | nil,
          cover_url: String.t() | nil,
          date: Date.t(),
          chat: float() | nil,
          streamer: float() | nil,
          voters: integer(),
          minutes: integer()
        }

  @type t :: %{
          year: integer(),
          streamer: String.t(),
          totals: %{
            sessions: integer(),
            albums: integer(),
            singles: integer(),
            minutes: integer(),
            votes: integer(),
            voters: integer()
          },
          months: [%{month: 1..12, albums: [session()], best: session() | nil}],
          attendance: [session()],
          albums: [session()],
          singles: [session()],
          runs: [run()],
          sessions: [session()]
        }

  @typedoc "A best run of the chat on an album session: its consecutive tracks, scored on /10, and their average."
  @type run :: %{session: session(), tracks: [%{number: integer(), name: String.t(), score: float()}], average: float()}

  @top 10
  @attendance 3
  # Best runs shown, one per album, and the chat voters each of their tracks needs
  @runs 3
  @run_voters 5

  @doc """
  Builds the year of a streamer.

  `albums` and `singles` rank what the chat scored best, once each, at most #{@top}. `attendance` gives the #{@attendance} sessions with the most viewers voting. `runs` gives the chat's #{@runs} best runs (`PremiereEcoute.Wrapped.Run`), one per album, each track voted by at least #{@run_voters} viewers. `sessions` lists every session, oldest first.
  """
  @spec build(User.t(), integer()) :: t()
  def build(%User{} = streamer, year) do
    counts = Sessions.count_votes_by_session(streamer, year)

    listened =
      streamer |> Sessions.list_sessions_by_year(year) |> Enum.flat_map(fn s -> Enum.map(session(s, counts[s.id]), &{s, &1}) end)

    sessions = Enum.map(listened, &elem(&1, 1))
    {albums, singles} = Enum.split_with(sessions, &(&1.kind == :album))
    votes = Sessions.count_chat_votes_by_year(streamer, year)

    %{
      year: year,
      streamer: streamer.username,
      totals: %{
        sessions: length(sessions),
        albums: albums |> Enum.uniq_by(& &1.id) |> length(),
        singles: singles |> Enum.uniq_by(& &1.id) |> length(),
        minutes: sessions |> Enum.map(& &1.minutes) |> Enum.sum(),
        votes: votes.votes,
        voters: votes.voters
      },
      months: Enum.map(1..12, &month(albums, &1)),
      attendance:
        sessions
        |> Enum.filter(&(&1.voters > 0))
        |> Enum.sort_by(&{&1.voters, Date.to_gregorian_days(&1.date)}, :desc)
        |> Enum.take(@attendance),
      albums: albums |> ranked() |> Enum.take(@top),
      singles: singles |> ranked() |> Enum.take(@top),
      runs: runs(listened, Sessions.chat_track_scores_by_session(streamer, year)),
      sessions: sessions
    }
  end

  # The best run of each album session, the best first, each album once
  defp runs(listened, scores) do
    listened
    |> Enum.flat_map(fn
      {%ListeningSession{id: id, vote_options: options}, %{kind: :album} = session} ->
        case scores |> Map.get(id, []) |> on_ten(Scale.of(options)) |> Run.best() do
          nil -> []
          run -> [{Run.rank(run), session, run}]
        end

      _ ->
        []
    end)
    |> Enum.sort_by(fn {rank, _session, run} -> {rank, run.average} end, :desc)
    |> Enum.uniq_by(fn {_rank, session, _run} -> session.id end)
    |> Enum.take(@runs)
    |> Enum.map(fn {_rank, session, run} ->
      %{session: session, tracks: Enum.map(run.tracks, &Map.take(&1, [:number, :name, :score])), average: run.average}
    end)
  end

  # Tracks enough viewers voted on, their average brought to /10 (not rounded: runs are ranked on it)
  defp on_ten(_tracks, nil), do: []

  defp on_ten(tracks, scale) do
    for %{voters: voters} = track <- tracks,
        voters >= @run_voters,
        score = track.score * 10 / scale,
        score <= 10,
        do: %{track | score: score}
  end

  # A single published as an album counts as a single, named after its opening track, under the album's id
  defp session(%ListeningSession{album: %Album{} = album} = session, counts) do
    if Listens.single?(album) do
      single = Listens.as_single(album)
      [entry(session, counts, :single, %{album | name: single.name}, div(single.duration_ms || 0, 60_000))]
    else
      [entry(session, counts, :album, album, div(Album.total_duration(album), 60_000))]
    end
  end

  defp session(%ListeningSession{single: %Single{} = single} = session, counts),
    do: [entry(session, counts, :single, single, div(single.duration_ms || 0, 60_000))]

  defp session(_session, _counts), do: []

  defp entry(session, counts, kind, record, length) do
    scale = Scale.of(session.vote_options)
    summary = summary(session.report)
    counts = counts || %{voters: 0, streamer: 0}

    %{
      id: {record.__struct__, record.id},
      kind: kind,
      name: record.name,
      artist: artist(record),
      cover_url: record.cover_url,
      date: DateTime.to_date(session.started_at),
      chat: if(counts.voters > 0, do: score(summary["viewer_score"], scale)),
      streamer: if(counts.streamer > 0, do: score(summary["streamer_score"], scale)),
      voters: counts.voters,
      minutes: minutes(session, length)
    }
  end

  # A score on /10, or nil for a value the scale cannot give
  defp score(value, scale) do
    case Scale.normalize(value, scale) do
      score when is_float(score) and score >= 0 and score <= 10 -> score
      _ -> nil
    end
  end

  defp summary(%{session_summary: %{} = summary}), do: summary
  defp summary(_report), do: %{}

  defp artist(%{artists: [%{name: name} | _]}), do: name
  defp artist(_record), do: nil

  # Time live with the chat; the length of the record for a session that never ended
  defp minutes(%ListeningSession{started_at: %DateTime{} = started, ended_at: %DateTime{} = ended}, _length),
    do: max(DateTime.diff(ended, started, :minute), 0)

  defp minutes(_session, length), do: length

  # An album counts in the month its session started
  defp month(albums, month) do
    in_month = Enum.filter(albums, &(&1.date.month == month))

    %{month: month, albums: in_month, best: in_month |> ranked() |> List.first()}
  end

  # Best chat score first, each album or single once with its best session; ties go to the session
  # with the most voters, then to the latest
  defp ranked(sessions) do
    sessions
    |> Enum.filter(& &1.chat)
    |> Enum.sort_by(&{&1.chat, &1.voters, Date.to_gregorian_days(&1.date)}, :desc)
    |> Enum.uniq_by(& &1.id)
  end
end
