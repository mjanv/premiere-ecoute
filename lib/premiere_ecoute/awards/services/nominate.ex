defmodule PremiereEcoute.Awards.Services.Nominate do
  @moduledoc """
  Curates the nominees of a draft award.

  Nominees are imported from the album sessions the streamer ran during the award year (one nominee per album, scored with its best viewer score), or added one by one from a Spotify search for albums listened outside of the sessions. Nominees can only change while the award is a draft, so every viewer ranks the same list.
  """

  import Ecto.Query

  alias PremiereEcoute.Awards.Award
  alias PremiereEcoute.Awards.Nominee
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.Retrospective.Report

  @doc """
  Imports the albums of the streamer's stopped album sessions of the award year.

  Albums already nominated are skipped. Pass `min_score: float` to keep only albums whose best viewer score reaches it. Returns the award with its nominees.
  """
  @spec from_sessions(Award.t(), keyword()) :: {:ok, Award.t()} | {:error, :invalid_status}
  def from_sessions(award, opts \\ [])

  def from_sessions(%Award{status: :draft} = award, opts) do
    min_score = Keyword.get(opts, :min_score)
    now = DateTime.truncate(DateTime.utc_now(), :second)

    award
    |> session_albums()
    |> Enum.reject(fn %{viewer_score: score} -> min_score && (is_nil(score) or score < min_score) end)
    |> Enum.map(&Map.merge(&1, %{award_id: award.id, source: :session, inserted_at: now, updated_at: now}))
    |> then(&Repo.insert_all(Nominee, &1, on_conflict: :nothing))

    {:ok, Award.get(award.id)}
  end

  def from_sessions(_award, _opts), do: {:error, :invalid_status}

  @doc """
  Nominates an album found outside of the sessions, typically from `search_albums/1` of the Spotify API.

  If the album was already imported from a session, the existing nominee is kept.
  """
  @spec outside(Award.t(), Album.t()) :: {:ok, Award.t()} | {:error, :invalid_status | :already_nominated | Ecto.Changeset.t()}
  def outside(%Award{status: :draft} = award, %Album{} = album) do
    attrs = %{
      award_id: award.id,
      source: :outside,
      spotify_id: Map.get(album.provider_ids, :spotify),
      name: album.name,
      artist: artist_name(album),
      cover_url: album.cover_url
    }

    case Nominee.create(struct(Nominee, attrs)) do
      {:ok, _nominee} -> {:ok, Award.get(award.id)}
      {:error, changeset} -> if(unique_error?(changeset), do: {:error, :already_nominated}, else: {:error, changeset})
    end
  end

  def outside(_award, _album), do: {:error, :invalid_status}

  @doc "Removes a nominee from a draft award."
  @spec remove(Award.t(), integer()) :: {:ok, Award.t()} | {:error, :invalid_status | :not_found}
  def remove(%Award{status: :draft, id: award_id}, nominee_id) do
    case Nominee.get_by(id: nominee_id, award_id: award_id) do
      nil -> {:error, :not_found}
      nominee -> with {:ok, _} <- Nominee.delete(nominee), do: {:ok, Award.get(award_id)}
    end
  end

  def remove(_award, _nominee_id), do: {:error, :invalid_status}

  # One row per album, keeping the session with the best numeric viewer score.
  defp session_albums(%Award{user_id: user_id, year: year}) do
    from(s in ListeningSession,
      join: a in Album,
      on: s.album_id == a.id,
      left_join: r in Report,
      on: r.session_id == s.id,
      where: s.user_id == ^user_id and s.status == :stopped and s.source == :album,
      where: fragment("EXTRACT(year FROM ?) = ?", s.started_at, ^year),
      preload: [album: {a, :artists}],
      select: {s, r.session_summary}
    )
    |> Repo.all()
    |> Enum.map(fn {session, summary} -> {session, score(summary)} end)
    |> Enum.group_by(fn {session, _} -> session.album_id end)
    |> Enum.map(fn {_album_id, sessions} ->
      {session, score} = Enum.max_by(sessions, fn {_, score} -> score || -1.0 end)
      album = Album.put_artist(session.album)

      %{
        album_id: album.id,
        session_id: session.id,
        spotify_id: Map.get(album.provider_ids, :spotify),
        name: album.name,
        artist: artist_name(album),
        cover_url: album.cover_url,
        viewer_score: score
      }
    end)
  end

  defp unique_error?(%Ecto.Changeset{errors: errors}),
    do: Enum.any?(errors, fn {_field, {_message, meta}} -> Keyword.get(meta, :constraint) == :unique end)

  defp score(%{"viewer_score" => score}) when is_number(score), do: score / 1
  defp score(_summary), do: nil

  defp artist_name(%Album{artist: %{name: name}}), do: name
  defp artist_name(%Album{artist: name}) when is_binary(name), do: name
  defp artist_name(_album), do: "Unknown"
end
