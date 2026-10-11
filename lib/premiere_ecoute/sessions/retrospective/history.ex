defmodule PremiereEcoute.Sessions.Retrospective.History do
  @moduledoc """
  Business logic for the streamer dashboard functionality.
  Provides queries and data aggregation for displaying albums listened during time periods.
  """

  import Ecto.Query, warn: false

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Playlist
  alias PremiereEcoute.Discography.Playlist.Track, as: PlaylistTrack
  alias PremiereEcoute.Discography.Single
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.Retrospective.Report
  alias PremiereEcoute.Sessions.Scores.Vote

  @type time_period :: :all | :month | :year

  # Whether a session is voted on a scale that fits on /10: a "67" would be over everything else
  defmacrop fits_on_ten(session) do
    quote do
      fragment("NOT EXISTS (SELECT 1 FROM unnest(?) o WHERE o ~ '^[0-9]+$' AND o::integer > 10)", unquote(session).vote_options)
    end
  end

  @doc """
  Get all albums listened by a specific streamer during a time period.
  """
  @spec get_albums_by_period(User.t(), time_period(), map()) :: [map()]
  def get_albums_by_period(%User{id: user_id} = user, period, opts \\ %{}) do
    current_date = DateTime.utc_now()
    year = Map.get(opts, :year, current_date.year)
    month = Map.get(opts, :month, current_date.month)

    query =
      from s in ListeningSession,
        join: a in Album,
        on: s.album_id == a.id,
        left_join: r in Report,
        on: s.id == r.session_id,
        where: s.user_id == ^user_id,
        where: s.status == :stopped,
        select: %{session: s, album: a, report: r},
        order_by: [desc: s.started_at]

    case period do
      :month ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.started_at, ^year),
          where: fragment("EXTRACT(month FROM ?) = ?", s.started_at, ^month)

      :year ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.started_at, ^year)
    end
    |> Repo.all()
    |> Enum.map(fn item -> %{item | session: %{item.session | user: user}} end)
    |> put_album_artists()
  end

  @doc """
  Get all single-track sessions listened by a specific streamer during a time period.

  Pass `sort: :score` in `opts` to order results by viewer_score descending
  (sessions with no numeric score sort last, ties broken by started_at descending).
  """
  @spec get_singles_by_period(User.t(), time_period(), map()) :: [map()]
  def get_singles_by_period(%User{id: user_id} = user, period, opts \\ %{}) do
    current_date = DateTime.utc_now()
    year = Map.get(opts, :year, current_date.year)
    month = Map.get(opts, :month, current_date.month)
    sort = Map.get(opts, :sort, :date)

    query =
      from s in ListeningSession,
        join: sg in Single,
        on: s.single_id == sg.id,
        left_join: r in Report,
        on: s.id == r.session_id,
        where: s.user_id == ^user_id,
        where: s.status == :stopped,
        where: s.source == :track,
        select: %{session: s, single: sg, report: r},
        order_by: [desc: s.started_at]

    case period do
      :month ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.started_at, ^year),
          where: fragment("EXTRACT(month FROM ?) = ?", s.started_at, ^month)

      :year ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.started_at, ^year)
    end
    |> Repo.all()
    |> Enum.map(fn item -> %{item | session: %{item.session | user: user}} end)
    |> sort_by(sort)
  end

  defp sort_by(items, :date), do: items

  defp sort_by(items, :score) do
    Enum.sort_by(items, fn item -> viewer_score(item.report) end, :desc)
  end

  defp viewer_score(%Report{session_summary: %{"viewer_score" => score}}) when is_number(score), do: score
  defp viewer_score(_), do: -1

  @doc """
  Get all clip sessions listened by a specific streamer during a time period.
  """
  @spec get_clips_by_period(User.t(), time_period(), map()) :: [map()]
  def get_clips_by_period(%User{id: user_id} = user, period, opts \\ %{}) do
    current_date = DateTime.utc_now()
    year = Map.get(opts, :year, current_date.year)
    month = Map.get(opts, :month, current_date.month)

    query =
      from s in ListeningSession,
        join: sg in Single,
        on: s.single_id == sg.id,
        left_join: r in Report,
        on: s.id == r.session_id,
        where: s.user_id == ^user_id,
        where: s.status == :stopped,
        where: s.source == :clip,
        select: %{session: s, single: sg, report: r},
        order_by: [desc: s.started_at]

    case period do
      :month ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.started_at, ^year),
          where: fragment("EXTRACT(month FROM ?) = ?", s.started_at, ^month)

      :year ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.started_at, ^year)
    end
    |> Repo.all()
    |> Enum.map(fn item -> %{item | session: %{item.session | user: user}} end)
  end

  @doc """
  Get all playlist sessions listened by a specific streamer during a time period.
  """
  @spec get_playlists_by_period(User.t(), time_period(), map()) :: [map()]
  def get_playlists_by_period(%User{id: user_id} = user, period, opts \\ %{}) do
    current_date = DateTime.utc_now()
    year = Map.get(opts, :year, current_date.year)
    month = Map.get(opts, :month, current_date.month)

    query =
      from s in ListeningSession,
        join: p in Playlist,
        on: s.playlist_id == p.id,
        left_join: r in Report,
        on: s.id == r.session_id,
        where: s.user_id == ^user_id,
        where: s.status == :stopped,
        where: s.source == :playlist,
        select: %{session: s, playlist: p, report: r},
        order_by: [desc: s.started_at]

    case period do
      :month ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.started_at, ^year),
          where: fragment("EXTRACT(month FROM ?) = ?", s.started_at, ^month)

      :year ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.started_at, ^year)
    end
    |> Repo.all()
    |> Enum.map(fn item -> %{item | session: %{item.session | user: user}} end)
  end

  @doc """
  Get all votes casted by a specific viewer during a time period.
  """
  @spec get_votes_by_period(User.t(), time_period(), map()) :: [map()]
  def get_votes_by_period(%User{twitch: %{user_id: user_id}}, period, opts \\ %{}) do
    current_date = DateTime.utc_now()
    year = Map.get(opts, :year, current_date.year)
    month = Map.get(opts, :month, current_date.month)

    query =
      from v in Vote,
        join: s in ListeningSession,
        on: v.session_id == s.id,
        join: a in Album,
        on: s.album_id == a.id,
        join: u in User,
        on: u.id == s.user_id,
        where: v.viewer_id == ^user_id,
        where: v.value not in ["smash", "pass"],
        group_by: [s.id, s.share_token, u.username, a.id, a.name, a.cover_url],
        select: %{
          session_id: s.id,
          share_token: s.share_token,
          username: u.username,
          album: %Album{
            id: a.id,
            name: a.name,
            cover_url: a.cover_url
          },
          score: fragment("CASE WHEN ? THEN ROUND(AVG(CAST(? AS DECIMAL)), 1) END", fits_on_ten(s), v.value)
        },
        order_by: [desc: count(v.id)]

    case period do
      :month ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.inserted_at, ^year),
          where: fragment("EXTRACT(month FROM ?) = ?", s.inserted_at, ^month)

      :year ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.inserted_at, ^year)
    end
    |> Repo.all()
    |> put_album_artists()
  end

  @doc """
  Get all votes casted on singles by a specific viewer during a time period. The clips are in `get_clip_votes_by_period/3`.
  """
  @spec get_single_votes_by_period(User.t(), time_period(), map()) :: [map()]
  def get_single_votes_by_period(%User{twitch: %{user_id: user_id}}, period, opts \\ %{}) do
    current_date = DateTime.utc_now()
    year = Map.get(opts, :year, current_date.year)
    month = Map.get(opts, :month, current_date.month)

    query =
      from v in Vote,
        join: s in ListeningSession,
        on: v.session_id == s.id,
        join: sg in Single,
        on: s.single_id == sg.id,
        where: s.source != :clip,
        join: u in User,
        on: u.id == s.user_id,
        where: v.viewer_id == ^user_id,
        where: v.value not in ["smash", "pass"],
        group_by: [s.id, s.share_token, u.username, sg.id, sg.name, sg.cover_url],
        select: %{
          session_id: s.id,
          share_token: s.share_token,
          username: u.username,
          single: %Single{
            id: sg.id,
            name: sg.name,
            cover_url: sg.cover_url
          },
          score: fragment("CASE WHEN ? THEN ROUND(AVG(CAST(? AS DECIMAL)), 1) END", fits_on_ten(s), v.value)
        },
        order_by: [desc: count(v.id)]

    case period do
      :month ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.inserted_at, ^year),
          where: fragment("EXTRACT(month FROM ?) = ?", s.inserted_at, ^month)

      :year ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.inserted_at, ^year)
    end
    |> Repo.all()
    |> put_single_artists()
  end

  @doc """
  Get all votes casted on clip sessions by a specific viewer during a time period.
  """
  @spec get_clip_votes_by_period(User.t(), time_period(), map()) :: [map()]
  def get_clip_votes_by_period(%User{twitch: %{user_id: user_id}}, period, opts \\ %{}) do
    current_date = DateTime.utc_now()
    year = Map.get(opts, :year, current_date.year)
    month = Map.get(opts, :month, current_date.month)

    query =
      from v in Vote,
        join: s in ListeningSession,
        on: v.session_id == s.id,
        join: sg in Single,
        on: s.single_id == sg.id,
        where: s.source == :clip,
        join: u in User,
        on: u.id == s.user_id,
        where: v.viewer_id == ^user_id,
        where: v.value not in ["smash", "pass"],
        group_by: [s.id, s.share_token, u.username, sg.id, sg.name, sg.cover_url],
        select: %{
          session_id: s.id,
          share_token: s.share_token,
          username: u.username,
          single: %Single{
            id: sg.id,
            name: sg.name,
            cover_url: sg.cover_url
          },
          score: fragment("CASE WHEN ? THEN ROUND(AVG(CAST(? AS DECIMAL)), 1) END", fits_on_ten(s), v.value)
        },
        order_by: [desc: count(v.id)]

    case period do
      :month ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.inserted_at, ^year),
          where: fragment("EXTRACT(month FROM ?) = ?", s.inserted_at, ^month)

      :year ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.inserted_at, ^year)
    end
    |> Repo.all()
    |> put_single_artists()
  end

  @doc """
  Get all votes casted on playlist tracks by a specific viewer during a time period.
  """
  @spec get_playlist_votes_by_period(User.t(), time_period(), map()) :: [map()]
  def get_playlist_votes_by_period(%User{twitch: %{user_id: user_id}}, period, opts \\ %{}) do
    current_date = DateTime.utc_now()
    year = Map.get(opts, :year, current_date.year)
    month = Map.get(opts, :month, current_date.month)

    query =
      from v in Vote,
        join: s in ListeningSession,
        on: v.session_id == s.id,
        join: p in Playlist,
        on: s.playlist_id == p.id,
        join: u in User,
        on: u.id == s.user_id,
        where: v.viewer_id == ^user_id,
        where: v.value not in ["smash", "pass"],
        group_by: [s.id, s.share_token, u.username, p.id, p.title, p.owner_name, p.cover_url],
        select: %{
          session_id: s.id,
          share_token: s.share_token,
          username: u.username,
          playlist: %Playlist{
            id: p.id,
            title: p.title,
            owner_name: p.owner_name,
            cover_url: p.cover_url
          },
          score: fragment("CASE WHEN ? THEN ROUND(AVG(CAST(? AS DECIMAL)), 1) END", fits_on_ten(s), v.value)
        },
        order_by: [desc: count(v.id)]

    case period do
      :month ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.inserted_at, ^year),
          where: fragment("EXTRACT(month FROM ?) = ?", s.inserted_at, ^month)

      :year ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.inserted_at, ^year)
    end
    |> Repo.all()
  end

  @doc """
  Get top singles voted by a viewer during a time period, sorted by vote score descending.
  """
  @spec get_top_singles_by_period(User.t(), time_period(), map()) :: [map()]
  def get_top_singles_by_period(%User{twitch: %{user_id: user_id}}, period, opts \\ %{}) do
    current_date = DateTime.utc_now()
    year = Map.get(opts, :year, current_date.year)
    month = Map.get(opts, :month, current_date.month)

    query =
      from v in Vote,
        join: s in ListeningSession,
        on: v.session_id == s.id,
        join: sg in Single,
        on: s.single_id == sg.id,
        where: v.viewer_id == ^user_id,
        where: fragment("? ~ '^[0-9]+$'", v.value),
        where: fits_on_ten(s),
        select: %{
          single: %Single{
            id: sg.id,
            name: sg.name,
            cover_url: sg.cover_url,
            duration_ms: sg.duration_ms
          },
          score: v.value,
          voted_at: v.inserted_at
        },
        order_by: [
          desc: fragment("CAST(? AS DECIMAL)", v.value),
          desc: v.inserted_at
        ],
        limit: 10

    case period do
      :all ->
        query

      :month ->
        from v in query,
          where: fragment("EXTRACT(year FROM ?) = ?", v.inserted_at, ^year),
          where: fragment("EXTRACT(month FROM ?) = ?", v.inserted_at, ^month)

      :year ->
        from v in query,
          where: fragment("EXTRACT(year FROM ?) = ?", v.inserted_at, ^year)
    end
    |> Repo.all()
    |> put_single_artists()
  end

  # Loads the artists of all the singles at once: a join would repeat a vote for each artist of its single
  defp put_single_artists(entries) do
    singles =
      entries
      |> Enum.map(& &1.single)
      |> Enum.uniq_by(& &1.id)
      |> Repo.preload(:artists)
      |> Map.new(&{&1.id, Single.put_artist(&1)})

    Enum.map(entries, fn entry -> %{entry | single: singles[entry.single.id]} end)
  end

  @doc """
  Get top playlist tracks voted by a viewer during a time period, sorted by vote score descending.
  """
  @spec get_top_playlist_tracks_by_period(User.t(), time_period(), map()) :: [map()]
  def get_top_playlist_tracks_by_period(%User{twitch: %{user_id: user_id}}, period, opts \\ %{}) do
    current_date = DateTime.utc_now()
    year = Map.get(opts, :year, current_date.year)
    month = Map.get(opts, :month, current_date.month)

    query =
      from v in Vote,
        join: s in ListeningSession,
        on: v.session_id == s.id,
        join: p in Playlist,
        on: s.playlist_id == p.id,
        join: pt in PlaylistTrack,
        on: pt.playlist_id == p.id and pt.id == v.track_id,
        where: v.viewer_id == ^user_id,
        where: fragment("? ~ '^[0-9]+$'", v.value),
        where: fits_on_ten(s),
        select: %{
          track: %PlaylistTrack{
            id: pt.id,
            name: pt.name,
            artist: pt.artist,
            duration_ms: pt.duration_ms,
            playlist_id: pt.playlist_id,
            playlist: %Playlist{
              id: p.id,
              title: p.title,
              owner_name: p.owner_name,
              cover_url: p.cover_url
            }
          },
          score: v.value,
          voted_at: v.inserted_at
        },
        order_by: [
          desc: fragment("CAST(? AS DECIMAL)", v.value),
          desc: v.inserted_at
        ],
        limit: 10

    case period do
      :all ->
        query

      :month ->
        from v in query,
          where: fragment("EXTRACT(year FROM ?) = ?", v.inserted_at, ^year),
          where: fragment("EXTRACT(month FROM ?) = ?", v.inserted_at, ^month)

      :year ->
        from v in query,
          where: fragment("EXTRACT(year FROM ?) = ?", v.inserted_at, ^year)
    end
    |> Repo.all()
  end

  @doc """
  Get detailed track information for a specific album session.
  """
  @spec get_album_session_details(integer()) :: {:ok, map()} | {:error, :not_found | :report_unavailable}
  def get_album_session_details(session_id) do
    query =
      from s in ListeningSession,
        join: a in Album,
        on: s.album_id == a.id,
        where: s.id == ^session_id,
        preload: [album: [:tracks], user: []],
        select: s

    query
    |> Repo.one()
    |> case do
      nil ->
        {:error, :not_found}

      session ->
        case Report.fetch_or_generate(session) do
          {:ok, report} ->
            tracks =
              report.track_summaries
              |> Enum.map(fn track_summary ->
                id = track_summary[:track_id] || track_summary["track_id"]
                track = Enum.find(session.album.tracks, &(&1.id == id))
                %{track_album: track, track_summary: track_summary}
              end)

            {:ok, %{session: %{session | report: report}, tracks: tracks}}

          _ ->
            {:error, :report_unavailable}
        end
    end
  end

  @doc """
  Get detailed information for a specific single-track session.
  """
  @spec get_single_session_details(integer()) :: {:ok, map()} | {:error, :not_found | :report_unavailable}
  def get_single_session_details(session_id) do
    query =
      from s in ListeningSession,
        join: sg in Single,
        on: s.single_id == sg.id,
        where: s.id == ^session_id,
        preload: [user: []],
        select: {s, sg}

    query
    |> Repo.one()
    |> case do
      nil ->
        {:error, :not_found}

      {session, single} ->
        case Report.fetch_or_generate(session) do
          {:ok, report} -> {:ok, %{session: %{session | report: report}, single: single}}
          _ -> {:error, :report_unavailable}
        end
    end
  end

  @doc """
  Get detailed information for a specific playlist session.
  """
  @spec get_playlist_session_details(integer()) :: {:ok, map()} | {:error, :not_found | :report_unavailable}
  def get_playlist_session_details(session_id) do
    query =
      from s in ListeningSession,
        join: p in Playlist,
        on: s.playlist_id == p.id,
        where: s.id == ^session_id,
        preload: [user: []],
        select: {s, p}

    query
    |> Repo.one()
    |> case do
      nil ->
        {:error, :not_found}

      {session, playlist} ->
        playlist = Repo.preload(playlist, :tracks)

        case Report.fetch_or_generate(session) do
          {:ok, report} ->
            tracks =
              report.track_summaries
              |> Enum.map(fn track_summary ->
                id = track_summary[:track_id] || track_summary["track_id"]
                track = Enum.find(playlist.tracks, &(&1.id == id))
                %{playlist_track: track, track_summary: track_summary}
              end)

            {:ok, %{session: %{session | report: report}, playlist: playlist, tracks: tracks}}

          _ ->
            {:error, :report_unavailable}
        end
    end
  end

  @doc """
  Get top tracks voted by a viewer during a time period, sorted by vote score descending.
  Returns a list of maps with a typed Track struct (with nested Album), the score string, and the vote timestamp.
  Excludes non-numeric votes (smash/pass). Limited to 10 results.
  """
  @spec get_top_tracks_by_period(User.t(), time_period(), map()) :: [map()]
  def get_top_tracks_by_period(%User{twitch: %{user_id: user_id}}, period, opts \\ %{}) do
    current_date = DateTime.utc_now()
    year = Map.get(opts, :year, current_date.year)
    month = Map.get(opts, :month, current_date.month)

    query =
      from v in Vote,
        join: s in ListeningSession,
        on: v.session_id == s.id,
        join: a in Album,
        on: s.album_id == a.id,
        join: t in Album.Track,
        on: t.album_id == a.id and t.id == v.track_id,
        where: v.viewer_id == ^user_id,
        where: fragment("? ~ '^[0-9]+$'", v.value),
        where: fits_on_ten(s),
        select: %{
          track: %Album.Track{
            id: t.id,
            name: t.name,
            track_number: t.track_number,
            duration_ms: t.duration_ms,
            album_id: t.album_id,
            album: %Album{
              id: a.id,
              name: a.name,
              cover_url: a.cover_url
            }
          },
          score: v.value,
          voted_at: v.inserted_at
        },
        order_by: [
          desc: fragment("CAST(? AS DECIMAL)", v.value),
          desc: v.inserted_at
        ],
        limit: 10

    case period do
      :all ->
        query

      :month ->
        from v in query,
          where: fragment("EXTRACT(year FROM ?) = ?", v.inserted_at, ^year),
          where: fragment("EXTRACT(month FROM ?) = ?", v.inserted_at, ^month)

      :year ->
        from v in query,
          where: fragment("EXTRACT(year FROM ?) = ?", v.inserted_at, ^year)
    end
    |> Repo.all()
    |> put_album_artists()
  end

  # Loads the artists of all the albums at once: a join would repeat an entry for each artist of its album
  defp put_album_artists(entries) do
    albums =
      entries
      |> Enum.map(&entry_album/1)
      |> Enum.uniq_by(& &1.id)
      |> Repo.preload(:artists)
      |> Map.new(&{&1.id, Album.put_artist(&1)})

    Enum.map(entries, fn
      %{album: album} = entry -> %{entry | album: albums[album.id]}
      entry -> put_in(entry.track.album, albums[entry.track.album_id])
    end)
  end

  defp entry_album(%{album: album}), do: album
  defp entry_album(%{track: %{album: album}}), do: album

  @doc "When a streamer started their last listening session, nil if never."
  @spec last_session_at(User.t()) :: DateTime.t() | nil
  def last_session_at(%User{id: user_id}) do
    Repo.one(from s in ListeningSession, where: s.user_id == ^user_id and s.status == :stopped, select: max(s.started_at))
  end

  @doc "When a viewer last voted, nil if never."
  @spec last_vote_at(User.t()) :: DateTime.t() | nil
  def last_vote_at(%User{twitch: %{user_id: viewer_id}}) do
    Repo.one(from v in Vote, where: v.viewer_id == ^viewer_id, select: max(v.inserted_at))
  end

  def last_vote_at(%User{}), do: nil

  @doc """
  Get all albums listened by a specific viewer during a time period.
  """
  @spec get_tracks_by_period(integer(), integer(), time_period(), map()) :: [map()]
  def get_tracks_by_period(user_id, n, period, opts \\ %{}) do
    current_date = DateTime.utc_now()
    year = Map.get(opts, :year, current_date.year)
    month = Map.get(opts, :month, current_date.month)

    query =
      from v in Vote,
        join: s in ListeningSession,
        on: v.session_id == s.id,
        join: a in Album,
        on: s.album_id == a.id,
        join: t in Album.Track,
        on: t.album_id == a.id and t.id == v.track_id,
        where: v.viewer_id == ^user_id,
        where: fragment("? ~ '^[0-9]+$'", v.value),
        group_by: [t.id, t.name, t.album_id, a.name],
        # on calcule le score moyen pour le ORDER BY uniquement
        select: %Album.Track{
          id: t.id,
          name: t.name,
          album_id: t.album_id,
          track_id: t.track_id,
          album: %Album{
            name: a.name
          }
        },
        order_by: [desc: fragment("AVG(CAST(? AS DECIMAL))", v.value)],
        limit: ^n

    case period do
      :month ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.inserted_at, ^year),
          where: fragment("EXTRACT(month FROM ?) = ?", s.inserted_at, ^month)

      :year ->
        from s in query,
          where: fragment("EXTRACT(year FROM ?) = ?", s.inserted_at, ^year)
    end
    |> Repo.all()
  end

  @typedoc "A vote of a viewer with what its session was about: the album or single played, its vote scale and the name of its streamer."
  @type viewer_vote :: %{
          session_id: integer(),
          album_id: integer() | nil,
          single_id: integer() | nil,
          streamer: String.t(),
          vote_options: [String.t()],
          track_id: integer() | nil,
          scope: :track | :album,
          value: String.t(),
          voted_at: DateTime.t()
        }

  # A session requested by a viewer (ZEvent donations, for instance) is not part of anyone's Wrapped
  defmacrop not_requested(session) do
    quote do: fragment("coalesce(?->>'submitter', '') = ''", unquote(session).options)
  end

  @doc """
  Lists the votes a user, or a Twitch account given by its id, cast during a year in album sessions (`:album`) or single sessions (`:track`).

  Sessions requested by a viewer are left out, here and in every query of a year below. Every other vote of their Twitch account counts, whatever the visibility of the session and whether or not it was cast as the streamer. A vote belongs to the UTC year it was cast in.
  """
  @spec get_viewer_votes_by_year(User.t() | String.t(), integer(), :album | :track) :: [viewer_vote()]
  def get_viewer_votes_by_year(%User{twitch: %{user_id: viewer_id}}, year, source) when is_binary(viewer_id),
    do: get_viewer_votes_by_year(viewer_id, year, source)

  def get_viewer_votes_by_year(viewer_id, year, source) when is_binary(viewer_id) do
    {from, to} = year_bounds(year)

    Repo.all(
      from v in Vote,
        join: s in ListeningSession,
        on: v.session_id == s.id,
        join: u in User,
        on: u.id == s.user_id,
        where: v.viewer_id == ^viewer_id,
        where: v.inserted_at >= ^from and v.inserted_at < ^to,
        where: s.source == ^source,
        where: not_requested(s),
        select: %{
          session_id: s.id,
          album_id: s.album_id,
          single_id: s.single_id,
          streamer: u.username,
          vote_options: s.vote_options,
          track_id: v.track_id,
          scope: v.scope,
          value: v.value,
          voted_at: v.inserted_at
        }
    )
  end

  def get_viewer_votes_by_year(_user, _year, _source), do: []

  @doc "Lists the ids of the users whose Twitch account voted in an album or a single session during a year."
  @spec list_voter_ids(integer()) :: [integer()]
  def list_voter_ids(year) do
    viewers = from(v in votes_of_year(year), distinct: true, select: v.viewer_id)

    Repo.all(from(u in User, join: t in assoc(u, :twitch), where: t.user_id in subquery(viewers), select: u.id))
  end

  @doc "Lists the Twitch accounts that voted in an album or a single session during a year and belong to no user, with the time of their last vote."
  @spec list_guest_voters(integer()) :: [{String.t(), DateTime.t()}]
  def list_guest_voters(year) do
    users = from(u in User, join: t in assoc(u, :twitch), where: t.user_id == parent_as(:vote).viewer_id)

    Repo.all(
      from v in votes_of_year(year),
        where: not exists(users),
        group_by: v.viewer_id,
        select: {v.viewer_id, max(v.inserted_at)}
    )
  end

  defp votes_of_year(year) do
    {from, to} = year_bounds(year)

    from v in Vote,
      as: :vote,
      join: s in ListeningSession,
      on: v.session_id == s.id,
      where: v.inserted_at >= ^from and v.inserted_at < ^to,
      where: s.source in [:album, :track],
      where: not_requested(s)
  end

  @doc "When a Twitch account last voted in an album or a single session of a year, or `nil`."
  @spec last_vote_at(String.t(), integer()) :: DateTime.t() | nil
  def last_vote_at(viewer_id, year) do
    Repo.aggregate(from(v in votes_of_year(year), where: v.viewer_id == ^viewer_id), :max, :inserted_at)
  end

  @doc "Counts the album and single sessions a streamer started during a year."
  @spec count_sessions_by_year(User.t(), integer()) :: integer()
  def count_sessions_by_year(%User{id: streamer_id}, year) do
    streamer_id |> streamer_sessions(year) |> Repo.aggregate(:count)
  end

  @doc "Counts the listening sessions all the streamers (not the admins) held during a year, whatever they listened to."
  @spec count_streamer_sessions(integer()) :: integer()
  def count_streamer_sessions(year) do
    {from, to} = year_bounds(year)

    Repo.aggregate(
      from(s in ListeningSession,
        join: u in assoc(s, :user),
        where: u.role == :streamer and s.status == :stopped,
        where: s.started_at >= ^from and s.started_at < ^to
      ),
      :count
    )
  end

  @doc "Lists the album and single sessions a streamer started during a year, oldest first, with their album (artists and tracks) or single (artists) and report."
  @spec list_sessions_by_year(User.t(), integer()) :: [ListeningSession.t()]
  def list_sessions_by_year(%User{id: streamer_id}, year) do
    streamer_id
    |> streamer_sessions(year)
    |> order_by([s], asc: s.started_at)
    |> preload([:report, album: [:artists, :tracks], single: [:artists]])
    |> Repo.all()
  end

  @doc "Counts the votes of the chat (the streamer's own left out) in the album and single sessions a streamer started during a year, and the viewers who cast them."
  @spec count_chat_votes_by_year(User.t(), integer()) :: %{votes: integer(), voters: integer()}
  def count_chat_votes_by_year(%User{id: streamer_id}, year) do
    Repo.one(
      from v in Vote,
        join: s in subquery(streamer_sessions(streamer_id, year)),
        on: v.session_id == s.id,
        where: v.is_streamer == false,
        select: %{votes: count(v.id), voters: count(v.viewer_id, :distinct)}
    )
  end

  @doc """
  Counts the votes in each album and single session a streamer started during a year.

  Gives, by session id, the viewers of the chat who voted and the votes the streamer cast. A session without any vote is left out.
  """
  @spec count_votes_by_session(User.t(), integer()) :: %{integer() => %{voters: integer(), streamer: integer()}}
  def count_votes_by_session(%User{id: streamer_id}, year) do
    from(v in Vote,
      join: s in subquery(streamer_sessions(streamer_id, year)),
      on: v.session_id == s.id,
      group_by: v.session_id,
      select: {v.session_id, filter(count(v.viewer_id, :distinct), not v.is_streamer), filter(count(v.id), v.is_streamer)}
    )
    |> Repo.all()
    |> Map.new(fn {session_id, voters, streamer} -> {session_id, %{voters: voters, streamer: streamer}} end)
  end

  @doc """
  Gives, by album session id, the chat's average and its number of voters on each track the chat voted on with a number: the raw average on the scale of the session, the streamer's own votes left out.
  """
  @spec chat_track_scores_by_session(User.t(), integer()) :: %{
          integer() => [%{number: integer(), name: String.t(), score: float(), voters: integer()}]
        }
  def chat_track_scores_by_session(%User{id: streamer_id}, year) do
    from(v in Vote,
      join: s in subquery(streamer_sessions(streamer_id, year)),
      on: v.session_id == s.id and s.source == :album,
      join: t in Album.Track,
      on: t.id == v.track_id,
      where: v.scope == :track and not v.is_streamer and fragment("? ~ '^[0-9]+$'", v.value),
      group_by: [v.session_id, t.id],
      select: {v.session_id, t.track_number, t.name, avg(fragment("?::integer", v.value)), count(v.viewer_id, :distinct)}
    )
    |> Repo.all()
    |> Enum.group_by(&elem(&1, 0), fn {_session, number, name, score, voters} ->
      %{number: number, name: name, score: Decimal.to_float(score), voters: voters}
    end)
  end

  defp streamer_sessions(streamer_id, year) do
    {from, to} = year_bounds(year)

    from s in ListeningSession,
      where: s.user_id == ^streamer_id,
      where: s.source in [:album, :track],
      where: s.started_at >= ^from and s.started_at < ^to,
      where: not_requested(s)
  end

  defp year_bounds(year),
    do: {DateTime.new!(Date.new!(year, 1, 1), ~T[00:00:00]), DateTime.new!(Date.new!(year + 1, 1, 1), ~T[00:00:00])}
end
