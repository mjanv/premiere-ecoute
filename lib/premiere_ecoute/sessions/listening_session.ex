defmodule PremiereEcoute.Sessions.ListeningSession do
  @moduledoc """
  Listening session aggregate.

  Manages album and playlist listening sessions with status transitions (preparing/active/stopped), track navigation and markers, visibility controls (private/protected/public), vote tracking, and retrospective access control.
  """

  use PremiereEcouteCore.Aggregate,
    root: [
      user: [:twitch, :spotify],
      album: [:tracks, :artists],
      current_track: [],
      playlist: [:tracks],
      current_playlist_track: [],
      single: [:artists],
      track_markers: [],
      speech_markers: [],
      session_notes: []
    ],
    json: [:id, :status, :started_at, :ended_at, :user, :album, :current_track, :playlist, :single]

  alias PremiereEcoute.Accounts.Scope
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Accounts.User.Follow
  alias PremiereEcoute.Accounts.User.OauthToken
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Playlist
  alias PremiereEcoute.Discography.Single
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Sessions.ListeningSession.SessionNote
  alias PremiereEcoute.Sessions.ListeningSession.SpeechMarker
  alias PremiereEcoute.Sessions.ListeningSession.TrackMarker
  alias PremiereEcoute.Sessions.Retrospective.Report
  alias PremiereEcoute.Sessions.Scores.Vote

  @vote_options %{
    "0-10" => ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10"],
    "1-5" => ["1", "2", "3", "4", "5"],
    "67" => ["6", "7", "67"],
    "smash-pass" => ["smash", "pass"]
  }

  @type t :: %__MODULE__{
          id: integer() | nil,
          status: atom(),
          source: atom(),
          name: String.t() | nil,
          vote_mode: atom(),
          visibility: atom(),
          started_at: DateTime.t() | nil,
          ended_at: DateTime.t() | nil,
          user: entity(User.t()),
          album: entity(Album.t()),
          current_track: entity(Album.Track.t()),
          playlist: entity(Playlist.t()),
          single: entity(Single.t()),
          report: entity(Report.t()),
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  schema "listening_sessions" do
    field :status, Ecto.Enum, values: [:preparing, :active, :stopped], default: :preparing
    field :source, Ecto.Enum, values: [:album, :playlist, :track, :free, :clip], default: :album
    field :name, :string
    field :share_token, :string
    field :vote_mode, Ecto.Enum, values: [:chat, :poll], default: :chat
    field :visibility, Ecto.Enum, values: [:private, :protected, :public], default: :protected
    field :replays, {:array, :map}, default: []
    field :options, :map, default: %{"votes" => 0, "scores" => 0, "next_track" => 0, "autostart" => true, "transcribe" => false}
    field :vote_options, {:array, :string}, default: ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10"]
    field :started_at, :utc_datetime
    field :ended_at, :utc_datetime

    belongs_to :user, User, foreign_key: :user_id

    belongs_to :album, Album, foreign_key: :album_id
    belongs_to :current_track, Album.Track, foreign_key: :current_track_id

    belongs_to :playlist, Playlist, foreign_key: :playlist_id
    belongs_to :current_playlist_track, Playlist.Track, foreign_key: :current_playlist_track_id

    belongs_to :single, Single, foreign_key: :single_id

    has_one :report, Report, foreign_key: :session_id
    has_many :track_markers, TrackMarker, foreign_key: :listening_session_id
    has_many :speech_markers, SpeechMarker, foreign_key: :listening_session_id
    has_many :session_notes, SessionNote, foreign_key: :listening_session_id

    timestamps(type: :utc_datetime)
  end

  @doc """
  Returns the vote options of a vote scale.
  """
  @spec vote_options(String.t()) :: [String.t()] | nil
  def vote_options(key), do: @vote_options[key]

  @doc """
  Preloads the associations of a session, a list of sessions or a result tuple.
  """
  @spec preload(t() | nil | [t()] | {:ok, t()} | {:error, term()}) :: t() | nil | [t()] | {:ok, t()} | {:error, term()}
  def preload({:ok, entity}), do: {:ok, preload(entity)}
  def preload({:error, reason}), do: {:error, reason}
  def preload(nil), do: nil
  # One query per association for the whole list, not for each session
  def preload(entities) when is_list(entities), do: entities |> super() |> Enum.map(&put_album_artist/1)

  def preload(%__MODULE__{} = session) do
    session
    |> super()
    |> put_album_artist()
  end

  @doc """
  Lists the sessions matching the clauses, with the artist of their album or single.
  """
  @spec all(keyword()) :: [t()]
  def all(clauses \\ []) do
    clauses |> super() |> Enum.map(&put_album_artist/1)
  end

  defp put_album_artist(%__MODULE__{album: %Album{} = album} = session),
    do: %{session | album: Album.put_artist(album)} |> put_single_artist()

  defp put_album_artist(session), do: put_single_artist(session)

  defp put_single_artist(%__MODULE__{single: %Single{} = single} = session),
    do: %{session | single: Single.put_artist(single)}

  defp put_single_artist(session), do: session

  @doc """
  Creates changeset for listening session.

  Validates and casts session attributes including status, source, visibility, options, vote options, timestamps, and foreign keys.
  """
  @spec changeset(Ecto.Schema.t(), map()) :: Ecto.Changeset.t()
  def changeset(listening_session, attrs) do
    listening_session
    |> cast(attrs, [
      :status,
      :source,
      :name,
      :share_token,
      :replays,
      :vote_mode,
      :visibility,
      :options,
      :vote_options,
      :started_at,
      :ended_at,
      :user_id,
      :album_id,
      :current_track_id,
      :playlist_id,
      :current_playlist_track_id,
      :single_id
    ])
    |> put_share_token()
    |> validate_required([])
    |> unique_constraint(:share_token)
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:album_id)
    |> foreign_key_constraint(:current_track_id)
    |> foreign_key_constraint(:current_playlist_track_id)
  end

  defp put_share_token(%Ecto.Changeset{data: %{share_token: nil}} = changeset) do
    put_change(changeset, :share_token, generate_share_token())
  end

  defp put_share_token(changeset), do: changeset

  defp generate_share_token do
    :crypto.strong_rand_bytes(6) |> Base.url_encode64(padding: false)
  end

  @doc """
  Starts a listening session.

  Transitions session from preparing to active status, sets started timestamp, and ensures user has no other active sessions.
  """
  @spec start(t()) :: {:ok, t()} | {:error, atom() | Ecto.Changeset.t()}
  def start(%__MODULE__{id: session_id, user_id: user_id} = session) do
    case has_active_session?(user_id, session_id) do
      true ->
        {:error, :active_session_exists}

      false ->
        session
        |> change()
        |> put_change(:status, :active)
        |> put_change(:started_at, DateTime.utc_now(:second))
        |> Repo.update()
    end
  end

  @doc """
  Stops an active listening session.

  Transitions session to stopped status, sets ended timestamp, and clears current track. Returns error if session is not active.
  """
  @spec stop(t()) :: {:ok, t()} | {:error, atom() | Ecto.Changeset.t()}
  def stop(%__MODULE__{status: :active} = session) do
    session
    |> change()
    |> put_change(:status, :stopped)
    |> put_change(:ended_at, DateTime.utc_now(:second))
    |> put_change(:current_track_id, nil)
    |> Repo.update()
    |> case do
      {:ok, session} -> {:ok, Repo.preload(session, current_track: [])}
      {:error, reason} -> {:error, reason}
    end
  end

  def stop(%__MODULE__{} = _session) do
    {:error, :invalid_status}
  end

  @doc """
  Creates a track marker recording when the current track started playing.
  """
  @spec add_track_marker(t()) :: {:ok, TrackMarker.t()} | {:error, Ecto.Changeset.t() | atom()}
  def add_track_marker(%__MODULE__{source: :album, current_track: track} = session)
      when not is_nil(track) do
    %TrackMarker{}
    |> TrackMarker.changeset(%{
      listening_session_id: session.id,
      track_id: track.id,
      track_number: track.track_number,
      started_at: DateTime.utc_now(:second)
    })
    |> Repo.insert()
  end

  def add_track_marker(%__MODULE__{source: :playlist, current_playlist_track: track, playlist: playlist} = session)
      when not is_nil(track) do
    # Calculate track position based on its order in the playlist
    track_number =
      playlist.tracks
      |> Enum.find_index(&(&1.id == track.id))
      |> case do
        nil -> 1
        index -> index + 1
      end

    %TrackMarker{}
    |> TrackMarker.changeset(%{
      listening_session_id: session.id,
      track_id: track.id,
      track_number: track_number,
      started_at: DateTime.utc_now(:second)
    })
    |> Repo.insert()
  end

  def add_track_marker(%__MODULE__{source: :free, single: single, track_markers: markers} = session)
      when not is_nil(single) do
    %TrackMarker{}
    |> TrackMarker.changeset(%{
      listening_session_id: session.id,
      track_id: single.id,
      track_number: length(markers) + 1,
      track_name: single.name,
      started_at: DateTime.utc_now(:second)
    })
    |> Repo.insert()
  end

  def add_track_marker(%__MODULE__{} = _session) do
    {:error, :no_current_track}
  end

  @doc "Adds a streamer note to the session, optionally linked to the current track marker."
  @spec add_note(t(), String.t(), integer() | nil) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def add_note(%__MODULE__{} = session, content, track_marker_id \\ nil) do
    with {:ok, _note} <-
           %SessionNote{}
           |> SessionNote.changeset(%{
             content: content,
             listening_session_id: session.id,
             track_marker_id: track_marker_id
           })
           |> Repo.insert() do
      {:ok, get(session.id)}
    end
  end

  @doc "Deletes a session note from the session."
  @spec delete_note(t(), SessionNote.t()) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def delete_note(%__MODULE__{} = session, %SessionNote{} = note) do
    with {:ok, _} <- Repo.delete(note) do
      {:ok, get(session.id)}
    end
  end

  @doc "Returns the most recent track marker ID for the session, or nil if none."
  @spec current_track_marker_id(t()) :: integer() | nil
  def current_track_marker_id(%__MODULE__{track_markers: markers}) when is_list(markers) do
    markers
    |> Enum.sort_by(& &1.started_at, {:desc, DateTime})
    |> case do
      [%{id: id} | _] -> id
      [] -> nil
    end
  end

  def current_track_marker_id(_), do: nil

  @spec add_speech_marker(t(), integer(), integer(), String.t() | nil) ::
          {:ok, SpeechMarker.t()} | {:error, Ecto.Changeset.t()}
  @doc """
  Adds a speech marker at an offset from the start of the session.
  """
  def add_speech_marker(%__MODULE__{} = session, start_ms, end_ms, text \\ nil) do
    started_at =
      session.started_at
      |> DateTime.add(start_ms, :millisecond)
      |> DateTime.truncate(:second)

    %SpeechMarker{}
    |> SpeechMarker.changeset(%{
      listening_session_id: session.id,
      started_at: started_at,
      start_ms: start_ms,
      end_ms: end_ms,
      text: text
    })
    |> Repo.insert()
  end

  @doc """
  Updates the transcription text of an existing speech marker.
  """
  @spec update_speech_marker_text(SpeechMarker.t(), String.t()) ::
          {:ok, SpeechMarker.t()} | {:error, Ecto.Changeset.t()}
  def update_speech_marker_text(%SpeechMarker{} = marker, text) do
    marker
    |> SpeechMarker.changeset(%{text: text})
    |> Repo.update()
  end

  @doc """
  Advances to the next track in the session.

  For albums, moves to the next track by track number. For playlists, uses track order. Returns error if no more tracks available.
  """
  @spec next_track(t()) :: {:ok, t()} | {:error, atom() | Ecto.Changeset.t()}
  def next_track(%__MODULE__{source: :playlist} = session) do
    %{playlist: %{tracks: tracks}, current_playlist_track: current_track} =
      Repo.preload(session, playlist: [:tracks], current_playlist_track: [])

    current_track
    |> case do
      nil ->
        List.first(tracks, nil)

      current ->
        current_index = Enum.find_index(tracks, &(&1.id == current.id))

        if current_index == length(tracks) - 1 do
          nil
        else
          Enum.at(tracks, current_index + 1)
        end
    end
    |> case do
      nil -> {:error, :no_tracks_left}
      track -> current_track(session, track.id)
    end
  end

  def next_track(%__MODULE__{source: :album} = session) do
    session = Repo.preload(session, album: [:tracks, :artists], current_track: [])
    tracks = Enum.sort_by(session.album.tracks, & &1.track_number)

    session.current_track
    |> case do
      nil ->
        hd(tracks).id

      current_track ->
        current_index = Enum.find_index(tracks, &(&1.id == current_track.id))

        if current_index == length(tracks) - 1 do
          nil
        else
          Enum.at(tracks, current_index + 1).id
        end
    end
    |> case do
      nil -> {:error, :no_tracks_left}
      track_id -> current_track(session, track_id)
    end
  end

  @doc """
  Returns to the previous track in the session.

  For albums, moves to the previous track by track number. For playlists, uses track order. Returns error if at first track or no previous track available.
  """
  @spec previous_track(t()) :: {:ok, t()} | {:error, atom() | Ecto.Changeset.t()}
  def previous_track(%__MODULE__{source: :playlist} = session) do
    %{playlist: %{tracks: tracks}, current_playlist_track: current_track} =
      Repo.preload(session, playlist: [:tracks], current_playlist_track: [])

    current_track
    |> case do
      nil ->
        nil

      current ->
        current_index = Enum.find_index(tracks, &(&1.id == current.id))

        if current_index == 0 do
          nil
        else
          Enum.at(tracks, current_index - 1)
        end
    end
    |> case do
      nil -> {:error, :no_tracks_left}
      track -> current_track(session, track.id)
    end
  end

  def previous_track(%__MODULE__{source: :album} = session) do
    session = Repo.preload(session, album: [:tracks, :artists], current_track: [])
    tracks = Enum.sort_by(session.album.tracks, & &1.track_number)

    session.current_track
    |> case do
      nil ->
        nil

      current_track ->
        current_index = Enum.find_index(tracks, &(&1.id == current_track.id))

        if current_index == 0 do
          nil
        else
          Enum.at(tracks, current_index - 1).id
        end
    end
    |> case do
      nil -> {:error, :no_tracks_left}
      track_id -> current_track(session, track_id)
    end
  end

  @doc """
  Sets the current track for the session.

  Updates the current track ID for album or playlist sessions and reloads associations.
  """
  @spec current_track(t(), integer()) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def current_track(%__MODULE__{source: :album} = session, track_id) do
    session
    |> change()
    |> put_change(:current_track_id, track_id)
    |> Repo.update()
    |> case do
      {:ok, session} -> {:ok, preload(session)}
      {:error, reason} -> {:error, reason}
    end
  end

  def current_track(%__MODULE__{source: :playlist} = session, track_id) do
    session
    |> change()
    |> put_change(:current_playlist_track_id, track_id)
    |> Repo.update()
    |> case do
      {:ok, session} -> {:ok, preload(session)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Retrieves active sessions from followed streamers.

  Returns all active listening sessions for streamers that the user follows.
  """
  @spec active_sessions(User.t()) :: [t()]
  def active_sessions(user) do
    from(s in __MODULE__,
      where: s.status == :active,
      join: f in Follow,
      on: f.followed_id == s.user_id,
      where: f.follower_id == ^user.id
    )
    |> Repo.all()
    |> preload()
  end

  @doc """
  Retrieves upcoming (active and preparing) sessions from followed streamers.

  Returns all active and preparing sessions for streamers that the user follows,
  active sessions sorted first.
  """
  @spec upcoming_sessions_from_followed(User.t()) :: [t()]
  def upcoming_sessions_from_followed(user) do
    from(s in __MODULE__,
      join: f in Follow,
      on: f.followed_id == s.user_id,
      where: f.follower_id == ^user.id and s.status in [:active, :preparing],
      order_by: [fragment("CASE status WHEN 'active' THEN 0 ELSE 1 END"), asc: s.inserted_at]
    )
    |> Repo.all()
    |> preload()
  end

  @doc """
  Retrieves upcoming sessions for a user.

  Returns all active and preparing listening sessions for the current user.
  """
  @spec upcoming_sessions(User.t()) :: [t()]
  def upcoming_sessions(user) do
    from(s in __MODULE__,
      where: s.user_id == ^user.id and s.status in [:active, :preparing],
      order_by: [fragment("CASE status WHEN 'active' THEN 0 ELSE 1 END"), asc: s.inserted_at]
    )
    |> Repo.all()
    |> preload()
  end

  @doc """
  Returns stopped album sessions from streamers the given user follows where the
  user (identified by their Twitch viewer id) cast no vote, ordered by most recent first.
  """
  @spec missed_sessions_from_followed(User.t(), String.t(), integer()) :: [t()]
  def missed_sessions_from_followed(user, twitch_viewer_id, limit \\ 10) do
    from(s in __MODULE__,
      as: :session,
      join: f in Follow,
      on: f.followed_id == s.user_id,
      where: f.follower_id == ^user.id and s.status == :stopped and s.source == :album,
      where: not exists(from(v in Vote, where: v.session_id == parent_as(:session).id and v.viewer_id == ^twitch_viewer_id)),
      order_by: [desc: s.started_at],
      limit: ^limit
    )
    |> Repo.all()
    |> preload()
  end

  @doc """
  Returns ids of followers of the session's streamer (identified by linked Twitch account) who cast no vote in this session.
  """
  @spec followers_who_missed(t()) :: [integer()]
  def followers_who_missed(%__MODULE__{id: session_id, user_id: streamer_id}) do
    from(f in Follow,
      join: t in OauthToken,
      as: :token,
      on: t.parent_id == f.follower_id and t.provider == :twitch,
      where: f.followed_id == ^streamer_id,
      where: not exists(from(v in Vote, where: v.session_id == ^session_id and v.viewer_id == parent_as(:token).user_id)),
      select: f.follower_id
    )
    |> Repo.all()
  end

  @doc """
  Returns all stopped sessions for a given album, ordered by most recent first.
  """
  @spec list_for_album(integer()) :: [t()]
  def list_for_album(album_id) do
    all(where: [album_id: album_id, status: :stopped], order_by: [desc: :started_at])
  end

  @doc """
  Lists the stopped sessions of a single, most recent first.
  """
  @spec list_for_single(integer()) :: [t()]
  def list_for_single(single_id) do
    all(where: [single_id: single_id, status: :stopped], order_by: [desc: :started_at])
  end

  @doc """
  Lists the stopped sessions of an artist.
  """
  @spec list_for_artist(integer()) :: [t()]
  def list_for_artist(artist_id) do
    album_sessions =
      from(s in __MODULE__,
        join: aa in "album_artists",
        on: aa.album_id == s.album_id,
        where: aa.artist_id == ^artist_id and s.status == :stopped,
        order_by: [desc: s.started_at]
      )
      |> Repo.all()
      |> preload()

    single_sessions =
      from(s in __MODULE__,
        join: sa in "single_artists",
        on: sa.single_id == s.single_id,
        where: sa.artist_id == ^artist_id and s.status == :stopped,
        order_by: [desc: s.started_at]
      )
      |> Repo.all()
      |> preload()

    (album_sessions ++ single_sessions)
    |> Enum.sort_by(& &1.started_at, {:desc, DateTime})
  end

  @doc """
  Retrieves last stopped sessions for a user.

  Returns all stopped listening sessions for the current user.
  """
  @spec stopped_sessions(User.t(), integer()) :: [t()]
  def stopped_sessions(user, limit \\ 10) do
    all(where: [user_id: user.id, status: :stopped, source: :album], order_by: [desc: :started_at], limit: limit)
  end

  @doc "Returns the last stopped sessions of a user, whatever they listened to, most recent first."
  @spec recent_sessions(User.t(), integer()) :: [t()]
  def recent_sessions(user, limit \\ 4) do
    all(where: [user_id: user.id, status: :stopped], order_by: [desc: :started_at], limit: limit)
  end

  @doc """
  Returns the last ended sessions of a user that are not private, whatever they listened to, most recent first.

  Protected sessions are included: they are listed to anyone, but opening one needs a logged-in user.
  """
  @spec shared_sessions(User.t(), integer()) :: [t()]
  def shared_sessions(%User{id: user_id}, limit \\ 20) do
    limit |> shared_sessions_query() |> where([s], s.user_id == ^user_id) |> Repo.all() |> Enum.map(&put_album_artist/1)
  end

  @doc "Returns the last ended sessions of the whole platform that are not private, with their streamer, most recent first."
  @spec latest_shared_sessions(integer()) :: [t()]
  def latest_shared_sessions(limit \\ 20) do
    limit |> shared_sessions_query() |> preload([:user]) |> Repo.all() |> Enum.map(&put_album_artist/1)
  end

  defp shared_sessions_query(limit) do
    from(s in __MODULE__,
      where: s.status == :stopped and s.visibility != :private and not is_nil(s.ended_at),
      order_by: [desc: s.ended_at],
      limit: ^limit,
      preload: [:playlist, album: :artists, single: :artists]
    )
  end

  @doc """
  Returns the albums listened most recently on the whole platform, private sessions left out, most recent first.

  They say nothing of who listened to them or how they were rated: they can be shown to anyone.
  """
  @spec latest_albums(integer()) :: [Album.t()]
  def latest_albums(limit \\ 12) do
    listened =
      from(s in __MODULE__,
        where: s.status == :stopped and s.source == :album and s.visibility != :private,
        group_by: s.album_id,
        select: %{album_id: s.album_id, at: max(s.started_at)}
      )

    from(a in Album,
      join: l in subquery(listened),
      on: l.album_id == a.id,
      where: not is_nil(a.cover_url),
      order_by: [desc: l.at],
      limit: ^limit
    )
    |> Repo.all()
  end

  @doc "Returns the total number of stopped sessions for a user."
  @spec count_stopped_sessions(User.t()) :: integer()
  def count_stopped_sessions(user) do
    count(all_query(where: [user_id: user.id, status: :stopped]), :id)
  end

  @doc "Returns the number of stopped sessions a user started during a year, whatever they listened to."
  @spec count_stopped_sessions(User.t(), integer()) :: integer()
  def count_stopped_sessions(user, year) do
    from(s in __MODULE__,
      where: s.user_id == ^user.id and s.status == :stopped,
      where: s.started_at >= ^DateTime.new!(Date.new!(year, 1, 1), ~T[00:00:00]),
      where: s.started_at < ^DateTime.new!(Date.new!(year + 1, 1, 1), ~T[00:00:00])
    )
    |> Repo.aggregate(:count)
  end

  @doc "Returns distinct stopped sessions a viewer has voted in, most recent first, up to limit."
  @spec viewer_voted_sessions(String.t(), integer()) :: [t()]
  def viewer_voted_sessions(twitch_user_id, limit \\ 12) do
    session_ids =
      from(v in Vote,
        where: v.viewer_id == ^twitch_user_id,
        select: v.session_id,
        distinct: true
      )
      |> Repo.all()

    __MODULE__
    |> where([s], s.id in ^session_ids and s.status == :stopped)
    |> order_by([s], desc: s.started_at)
    |> limit(^limit)
    |> Repo.all()
    |> preload()
  end

  @doc """
  Retrieves user's current session.

  Returns the most recent active or preparing session for the user, prioritizing active sessions.
  """
  @spec current_session(User.t() | nil) :: t() | nil
  def current_session(nil), do: nil

  def current_session(user) do
    from(s in __MODULE__,
      where: s.user_id == ^user.id and s.status in [:active, :preparing],
      order_by: [
        fragment(
          "CASE WHEN ? = 'active' THEN 0 WHEN ? = 'preparing' THEN 1 END",
          s.status,
          s.status
        ),
        desc: s.updated_at
      ],
      limit: 1
    )
    |> Repo.one()
    |> preload()
  end

  @doc """
  Retrieves user's active session.

  Returns the most recent active session for the user, or nil if no active session exists.
  """
  @spec get_active_session(User.t() | nil) :: t() | nil
  def get_active_session(nil), do: nil

  def get_active_session(%User{id: user_id}) do
    from(s in __MODULE__,
      where: s.user_id == ^user_id and s.status == :active,
      order_by: [desc: s.updated_at],
      limit: 1
    )
    |> Repo.one()
    |> preload()
  end

  @prepared_for_hours 2

  @doc """
  Returns the session the streamer is in: the most recent running one, else one prepared in the last two hours.

  A session prepared long ago and never started is abandoned, not pending.
  """
  @spec current(User.t() | nil) :: t() | nil
  def current(nil), do: nil

  def current(%User{id: user_id} = user) do
    case get_active_session(user) do
      nil ->
        since = DateTime.add(DateTime.utc_now(:second), -@prepared_for_hours * 3600)

        from(s in __MODULE__,
          where: s.user_id == ^user_id and s.status == :preparing and s.updated_at > ^since,
          order_by: [desc: s.updated_at],
          limit: 1
        )
        |> Repo.one()
        |> preload()

      session ->
        session
    end
  end

  @doc """
  Describes a session for a companion that only needs to show where the streamer is: its state, its source, its title and, for an album or a playlist, the position of the current track.

  A missing or stopped session is `:none`.
  """
  @spec summary(t() | nil) :: %{
          state: :none | :preparing | :active,
          source: atom() | nil,
          title: String.t() | nil,
          track_number: pos_integer() | nil,
          track_count: pos_integer() | nil
        }
  def summary(%__MODULE__{status: status} = session) when status in [:preparing, :active] do
    {track_number, track_count} = position(session)

    %{state: status, source: session.source, title: title(session), track_number: track_number, track_count: track_count}
  end

  def summary(_session), do: %{state: :none, source: nil, title: nil, track_number: nil, track_count: nil}

  defp position(%__MODULE__{source: :album, album: %{} = album, current_track: current}) do
    {current && current.track_number, album.total_tracks || length(album.tracks)}
  end

  defp position(%__MODULE__{source: :playlist, playlist: %{tracks: tracks}, current_playlist_track: current})
       when is_list(tracks) do
    index = current && Enum.find_index(tracks, &(&1.id == current.id))
    {index && index + 1, length(tracks)}
  end

  defp position(_session), do: {nil, nil}

  @doc """
  Returns the session's title.

  Extracts title from album name or playlist title depending on session source.
  """
  @spec title(t()) :: String.t()
  def title(%__MODULE__{source: :free, name: name}), do: name || "Free session"
  def title(%__MODULE__{album: nil, playlist: nil, single: nil}), do: ""
  def title(%__MODULE__{album: %{name: name}}), do: name
  def title(%__MODULE__{playlist: %{title: title}}), do: title
  def title(%__MODULE__{single: %{name: name}}), do: name

  @doc """
  Returns the URL of the cover of what the session listens to, if any.
  """
  @spec cover_url(t()) :: String.t() | nil
  def cover_url(%__MODULE__{album: %Album{cover_url: url}}), do: url
  def cover_url(%__MODULE__{playlist: %Playlist{cover_url: url}}), do: url
  def cover_url(%__MODULE__{single: %Single{cover_url: url}}), do: url
  def cover_url(_session), do: nil

  @doc """
  Returns the position of the current track and the number of tracks, or `nil` outside of an album or a playlist, or before the first track.
  """
  @spec progress(t()) :: {pos_integer(), pos_integer()} | nil
  def progress(%__MODULE__{source: :album, album: %Album{tracks: tracks}, current_track: %{id: id}}),
    do: tracks |> Enum.sort_by(& &1.track_number) |> position(id)

  def progress(%__MODULE__{source: :playlist, playlist: %Playlist{tracks: tracks}, current_playlist_track: %{id: id}}),
    do: position(tracks, id)

  def progress(_session), do: nil

  defp position(tracks, id) do
    with index when is_integer(index) <- Enum.find_index(tracks, &(&1.id == id)), do: {index + 1, length(tracks)}
  end

  @doc """
  Returns the submitter name stored for the session, if any.
  """
  @spec submitter(t()) :: String.t() | nil
  def submitter(%__MODULE__{options: options}), do: options["submitter"]

  @doc """
  Returns true when viewers cast a single vote for the whole album instead of one vote per track.
  """
  @spec album_vote?(t()) :: boolean()
  def album_vote?(%__MODULE__{options: %{"vote_scope" => "album"}}), do: true
  def album_vote?(_session), do: false

  @doc """
  Reads a single key out of the session's `options` map, or `default` when absent.
  """
  @spec option(t(), String.t(), term()) :: term()
  def option(%__MODULE__{options: options}, key, default \\ nil), do: Map.get(options || %{}, key, default)

  @doc """
  Fetches a session by its share token with preloaded associations.
  """
  @spec get_by_share_token(String.t()) :: t() | nil
  def get_by_share_token(token), do: get_by(share_token: token)

  @doc """
  Returns the shareable URL path segment for a session.

  Combines a slugified title with the unique share token:
  `artist-album-name-<token>` for album/playlist/single/clip modes,
  `free-session-<token>` for free mode.

  Works for all five session sources: :album, :playlist, :track, :free, :clip.
  """
  @spec share_path(t()) :: String.t()
  def share_path(%__MODULE__{share_token: token} = session) do
    slug =
      session
      |> title()
      |> Slug.slugify(separator: ?-)

    "#{slug}-#{token}"
  end

  @doc """
  Returns the absolute viewer URL for a session.

  Builds the URL from the endpoint config (scheme, host, port) and the session's
  share token, e.g. `https://premiere-ecoute.fr/sessions/username/share_token`.
  """
  @spec viewer_url(t(), String.t()) :: String.t()
  def viewer_url(%__MODULE__{share_token: share_token}, username) do
    url_config = Application.fetch_env!(:premiere_ecoute, PremiereEcouteWeb.Endpoint)[:url] || []
    scheme = Keyword.get(url_config, :scheme, "https")
    host = Keyword.get(url_config, :host, "premiere-ecoute.fr")
    port = Keyword.get(url_config, :port)

    base =
      if port && port not in [80, 443],
        do: "#{scheme}://#{host}:#{port}",
        else: "#{scheme}://#{host}"

    "#{base}/sessions/#{username}/#{share_token}"
  end

  @doc """
  Returns the session's artist name.

  Extracts artist from album, playlist owner, or single depending on session source.
  """
  @spec artist(t()) :: String.t()
  def artist(%__MODULE__{source: :free}), do: ""
  def artist(%__MODULE__{album: nil, playlist: nil, single: nil}), do: ""
  def artist(%__MODULE__{album: %{artist: %{name: name}}}), do: name
  def artist(%__MODULE__{album: %{artist: artist}}) when is_binary(artist), do: artist
  def artist(%__MODULE__{playlist: %{owner_name: owner_name}}), do: owner_name
  def artist(%__MODULE__{single: %{artist: %{name: name}}}), do: name
  def artist(%__MODULE__{single: %{artist: artist}}) when is_binary(artist), do: artist

  @doc """
  Returns the current track being played.

  Retrieves the current track from either album or playlist source.
  """
  @spec current_track(t()) :: Album.Track.t() | Playlist.Track.t() | nil
  def current_track(%__MODULE__{current_track: nil, current_playlist_track: nil}), do: nil
  def current_track(%__MODULE__{current_track: track, current_playlist_track: nil}), do: track
  def current_track(%__MODULE__{current_track: nil, current_playlist_track: track}), do: track

  @doc """
  Checks if track is currently playing in session.

  Compares track ID with session's current track ID for either album or playlist source.
  """
  @spec current?(t(), Album.Track.t() | Playlist.Track.t()) :: boolean()
  def current?(%__MODULE__{source: :album, current_track: %{id: id}}, %{id: id}), do: true
  def current?(%__MODULE__{source: :playlist, current_playlist_track: %{id: id}}, %{id: id}), do: true
  def current?(_, _), do: false

  @doc """
  Checks if session has a track currently playing.

  Returns true if session has a current track set for either album or playlist source.
  """
  @spec playing?(t()) :: boolean()
  def playing?(%__MODULE__{source: :album, current_track: nil}), do: false
  def playing?(%__MODULE__{source: :playlist, current_playlist_track: nil}), do: false
  def playing?(%__MODULE__{}), do: true

  @doc """
  Returns all tracks in the session.

  Retrieves track list from either album or playlist depending on session source.
  """
  @spec tracks(t()) :: [Album.Track.t()] | [Playlist.Track.t()]
  def tracks(%__MODULE__{source: :free}), do: []
  def tracks(%__MODULE__{album: nil, playlist: nil, single: nil}), do: []
  def tracks(%__MODULE__{album: %{tracks: tracks}}), do: tracks
  def tracks(%__MODULE__{playlist: %{tracks: tracks}}), do: tracks
  def tracks(%__MODULE__{single: %Single{}}), do: []

  @doc """
  Returns the primary entity (album, playlist, or single) associated with the session.
  """
  @spec entity(t()) :: Album.t() | Playlist.t() | Single.t() | nil
  def entity(%__MODULE__{source: :album, album: album}), do: album
  def entity(%__MODULE__{source: :playlist, playlist: playlist}), do: playlist
  def entity(%__MODULE__{source: :track, single: single}), do: single
  def entity(%__MODULE__{source: :clip, single: single}), do: single
  def entity(%__MODULE__{}), do: nil

  @doc """
  Calculates total duration of session in minutes.

  Sums duration of all tracks in the session and converts from milliseconds to minutes.
  """
  @spec total_duration(t()) :: integer()
  def total_duration(%__MODULE__{} = listening_session) do
    listening_session
    |> tracks()
    |> Enum.map(&(&1.duration_ms || 0))
    |> Enum.sum()
    |> div(60_000)
  end

  @doc """
  Checks if the given scope can view the retrospective for a session based on visibility settings.

  Returns `true` if:
  - The scope's user is an admin (can view all sessions)
  - Session is :public (anyone can view)
  - Session is :protected and scope has an authenticated user
  - Session is :private and scope's user is the session owner

  Returns `false` otherwise.
  """
  @spec can_view_retrospective?(t(), Scope.t()) :: boolean()
  def can_view_retrospective?(%__MODULE__{visibility: :public}, _scope), do: true
  def can_view_retrospective?(%__MODULE__{visibility: _}, %Scope{user: %User{role: :admin}}), do: true
  def can_view_retrospective?(%__MODULE__{visibility: :protected}, %Scope{user: %User{}}), do: true
  def can_view_retrospective?(%__MODULE__{visibility: :private, user_id: id}, %Scope{user: %User{id: id}}), do: true
  def can_view_retrospective?(%__MODULE__{}, _scope), do: false

  @doc "Fetches paginated sessions for admin, optionally filtered by user email, Twitch username, album name, or artist name."
  @spec list_for_admin(String.t(), pos_integer(), pos_integer()) :: Scrivener.Page.t()
  def list_for_admin(search \\ "", page_number, page_size) do
    __MODULE__
    |> then(fn q ->
      if search != "" do
        term = "%#{search}%"

        q
        |> join(:left, [s], u in assoc(s, :user), as: :user)
        |> join(:left, [s, u], tw in assoc(u, :twitch), as: :twitch)
        |> join(:left, [s], a in assoc(s, :album), as: :album)
        |> join(:left, [s, album: a], ar in assoc(a, :artists), as: :artist)
        |> where(
          [s, user: u, twitch: tw, album: a, artist: ar],
          ilike(u.email, ^term) or ilike(tw.username, ^term) or ilike(a.name, ^term) or ilike(ar.name, ^term)
        )
        |> distinct(true)
      else
        q
      end
    end)
    |> order_by(desc: :inserted_at)
    |> preload([:album, user: :twitch])
    |> Repo.paginate(page: page_number, page_size: page_size)
  end

  @doc """
  Returns session counts grouped by status.

  Issues a single `COUNT ... GROUP BY status` query instead of loading all sessions into memory.
  Returns a map like `%{preparing: 2, active: 1, stopped: 5}`.
  """
  @spec count_by_status() :: %{atom() => non_neg_integer()}
  def count_by_status do
    from(s in __MODULE__, group_by: s.status, select: {s.status, count(s.id)})
    |> Repo.all()
    |> Map.new()
  end

  @doc """
  Returns a paginated page of sessions for a user, ordered by status priority (active > preparing > stopped) then date descending.

  Accepts optional filters, all ignored when blank or `nil`:

  - `:q` - case-insensitive text matched against the session name, album name and artist, playlist title and owner, single name and artist
  - `:status` - one of `:preparing`, `:active`, `:stopped`
  - `:source` - one of `:album`, `:playlist`, `:track`, `:free`, `:clip`
  """
  @spec page_for_user(integer(), pos_integer(), pos_integer(), map()) :: Scrivener.Page.t()
  def page_for_user(user_id, page_number, page_size \\ 10, filters \\ %{}) do
    query =
      from s in __MODULE__,
        as: :session,
        left_join: a in assoc(s, :album),
        as: :album,
        left_join: p in assoc(s, :playlist),
        as: :playlist,
        left_join: sg in assoc(s, :single),
        as: :single,
        where: s.user_id == ^user_id,
        order_by: [
          fragment("CASE status WHEN 'active' THEN 1 WHEN 'preparing' THEN 2 ELSE 3 END"),
          desc: s.inserted_at
        ]

    page = query |> filter_sessions(filters) |> Repo.paginate(page: page_number, page_size: page_size)

    %{page | entries: Enum.map(page.entries, &preload/1)}
  end

  @doc """
  Returns the page following `page` for the user's sessions, or `page` itself when it is the last.
  """
  @spec next_page_for_user(integer(), Scrivener.Page.t(), map()) :: Scrivener.Page.t()
  def next_page_for_user(user_id, page, filters \\ %{})
  def next_page_for_user(_user_id, %Scrivener.Page{page_number: n, total_pages: n} = page, _filters), do: page

  def next_page_for_user(user_id, %Scrivener.Page{page_number: n, page_size: ps}, filters),
    do: page_for_user(user_id, n + 1, ps, filters)

  defp filter_sessions(query, filters) do
    query
    |> filter_by(:status, filters[:status])
    |> filter_by(:source, filters[:source])
    |> search(filters[:q])
  end

  defp filter_by(query, _field, nil), do: query
  defp filter_by(query, field, value), do: where(query, [session: s], field(s, ^field) == ^value)

  defp search(query, nil), do: query

  defp search(query, q) do
    case String.trim(q) do
      "" -> query
      term -> where(query, ^search_conditions("%" <> escape_like(term) <> "%"))
    end
  end

  defp search_conditions(pattern) do
    dynamic(
      [session: s, album: a, playlist: p, single: sg],
      ilike(s.name, ^pattern) or ilike(a.name, ^pattern) or ilike(p.title, ^pattern) or
        ilike(p.owner_name, ^pattern) or ilike(sg.name, ^pattern) or
        exists(
          from aa in "album_artists",
            join: ar in "artists",
            on: ar.id == aa.artist_id,
            where: aa.album_id == parent_as(:album).id and ilike(ar.name, ^pattern),
            select: 1
        ) or
        exists(
          from sa in "single_artists",
            join: ar in "artists",
            on: ar.id == sa.artist_id,
            where: sa.single_id == parent_as(:single).id and ilike(ar.name, ^pattern),
            select: 1
        )
    )
  end

  defp escape_like(term), do: String.replace(term, ~w(\\ % _), &("\\" <> &1))

  @doc """
  Updates the replay links for a session.

  Each replay is a map with "label" and "url" keys. Empty-URL entries are dropped, unless they belong to a
  configured replay still being looked for (they carry its `replay_id`).
  """
  @spec update_replays(t(), list(map())) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def update_replays(%__MODULE__{} = session, replays) do
    cleaned =
      Enum.reject(replays, fn r -> (r["url"] == nil or String.trim(r["url"]) == "") and is_nil(r["replay_id"]) end)

    session
    |> changeset(%{replays: cleaned})
    |> Repo.update()
  end

  defp has_active_session?(user_id, exclude_session_id) do
    from(s in __MODULE__,
      where: s.user_id == ^user_id and s.status == :active and s.id != ^exclude_session_id
    )
    |> Repo.exists?()
  end
end

# Returns share_token only; username is interpolated separately in ~p sigils.
defimpl Phoenix.Param, for: PremiereEcoute.Sessions.ListeningSession do
  def to_param(%{share_token: token}), do: token
end
