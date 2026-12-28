defmodule PremiereEcoute.Wrapped.Listens do
  @moduledoc """
  What a viewer voted on during a year.

  Takes the votes of a viewer from Sessions and the albums and singles from Discography, and merges them into a flat list of `PremiereEcoute.Wrapped.Listen`: one per album, per rated track and per single. An album of 2 tracks or fewer is a single published as an album and counts as a single. Playlist and free sessions are left out. Votes cast as a streamer count like the others. Scores are brought to a /10 scale so that sessions with different vote scales compare; sessions with a non-numeric scale keep a `nil` score (same rule as `Report.generate/1`).
  """

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Discography
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Single
  alias PremiereEcoute.Sessions
  alias PremiereEcoute.Wrapped.Listen
  alias PremiereEcoute.Wrapped.Listen.Result
  alias PremiereEcoute.Wrapped.Scale

  # Releases this short are singles: in 2026, every album played had either at most 2 tracks or at least 8
  @single_tracks 2

  @doc """
  Lists what a user, or a Twitch account given by its id, voted on during a year, oldest vote first: one listen per album, per rated track of these albums, and per single.
  """
  @spec all(User.t() | String.t(), integer()) :: [Listen.t()]
  def all(viewer, year) do
    Enum.sort_by(albums(viewer, year) ++ singles(viewer, year), & &1.result.voted_at, DateTime)
  end

  defp albums(viewer, year) do
    votes = Sessions.get_viewer_votes_by_year(viewer, year, :album)
    albums = votes |> Enum.map(& &1.album_id) |> Enum.uniq() |> Discography.list_albums_by_ids() |> Map.new(&{&1.id, &1})

    votes
    |> session_listens()
    |> Enum.group_by(& &1.album_id)
    |> Enum.flat_map(fn {album_id, listens} -> album_listens(albums[album_id], listens) end)
  end

  defp singles(viewer, year) do
    votes = Sessions.get_viewer_votes_by_year(viewer, year, :track)
    singles = votes |> Enum.map(& &1.single_id) |> Enum.uniq() |> Discography.list_singles_by_ids() |> Map.new(&{&1.id, &1})

    votes
    |> session_listens()
    |> Enum.group_by(& &1.single_id)
    |> Enum.flat_map(fn {single_id, listens} -> single_listens(singles[single_id], listens) end)
  end

  # One entry per session, with the scores of the viewer and of the chat
  defp session_listens(votes) do
    reports = votes |> Enum.map(& &1.session_id) |> Enum.uniq() |> Sessions.get_reports() |> Map.new(&{&1.session_id, &1})

    votes
    |> Enum.group_by(& &1.session_id)
    |> Enum.map(fn {session_id, votes} -> session_listen(votes, reports[session_id]) end)
  end

  defp session_listen([%{vote_options: options} = first | _] = votes, report) do
    scale = Scale.of(options)
    {album_votes, track_votes} = Enum.split_with(votes, &(&1.scope == :album))
    averages = report |> track_summaries() |> Map.new(&{&1["track_id"], &1})

    tracks =
      if scale do
        for vote <- track_votes do
          %{
            track_id: vote.track_id,
            score: Scale.normalize(vote.value, scale),
            chat_score: chat_score(averages[vote.track_id], scale),
            voted_at: vote.voted_at
          }
        end
      else
        []
      end

    %{
      album_id: first.album_id,
      single_id: first.single_id,
      streamer: first.streamer,
      voted_at: votes |> Enum.map(& &1.voted_at) |> Enum.min(DateTime),
      score: scale && session_score(album_votes, tracks, scale),
      chat_score: scale && chat_score(report && report.session_summary, scale),
      tracks: tracks
    }
  end

  defp track_summaries(%{track_summaries: [_ | _] = summaries}), do: summaries
  defp track_summaries(_report), do: []

  # Album vote first, else the average of the track votes
  defp session_score([%{value: value} | _], _tracks, scale), do: Scale.normalize(value, scale)
  defp session_score([], [], _scale), do: nil
  defp session_score([], tracks, _scale), do: tracks |> Enum.map(& &1.score) |> mean()

  defp chat_score(%{"viewer_score" => score}, scale) when is_number(score), do: Scale.normalize(score, scale)
  defp chat_score(_summary, _scale), do: nil

  defp mean(values) do
    case Enum.reject(values, &is_nil/1) do
      [] -> nil
      values -> Float.round(Enum.sum(values) / length(values), 1)
    end
  end

  defp album_listens(nil, _listens), do: []

  # A single published as an album counts as a single, so it neither makes the album count nor repeats as tracks
  defp album_listens(%Album{} = album, listens) do
    if single?(album), do: single_listens(as_single(album), listens), else: album_and_tracks(album, listens)
  end

  # The album, then each track the viewer rated
  defp album_and_tracks(album, listens) do
    tracks = Map.new(album.tracks, &{&1.id, %{&1 | album: album}})

    rated =
      for listen <- listens, vote <- listen.tracks, vote.score, track = tracks[vote.track_id] do
        result = %Result{voted_at: vote.voted_at, score: vote.score, chat_score: vote.chat_score, streamers: [listen.streamer]}

        %Listen{entity: track, result: result}
      end

    [%Listen{entity: album, result: result(listens)} | rated]
  end

  @doc "Whether an album is a single published as an album: #{@single_tracks} tracks or fewer."
  @spec single?(Album.t()) :: boolean()
  def single?(%Album{tracks: tracks}), do: length(tracks) <= @single_tracks

  @doc "The single an album stands for, named after its opening track."
  @spec as_single(Album.t()) :: Single.t()
  def as_single(%Album{tracks: tracks} = album) do
    track = Enum.min_by(tracks, & &1.track_number)

    %Single{
      name: track.name,
      provider_ids: track.provider_ids,
      artists: album.artists,
      cover_url: album.cover_url,
      duration_ms: track.duration_ms
    }
  end

  defp single_listens(nil, _listens), do: []
  defp single_listens(%Single{} = single, listens), do: [%Listen{entity: single, result: result(listens)}]

  # One result over every session an album or a single was played in
  defp result(listens) do
    %Result{
      voted_at: listens |> Enum.map(& &1.voted_at) |> Enum.min(DateTime),
      score: listens |> Enum.map(& &1.score) |> mean(),
      chat_score: listens |> Enum.map(& &1.chat_score) |> mean(),
      streamers: Enum.map(listens, & &1.streamer)
    }
  end
end
