defmodule PremiereEcoute.Sessions.Services.StreamMarker do
  @moduledoc """
  Twitch stream markers for listening sessions.

  Schedules the creation of a marker in the streamer's live stream when the session has the `twitch_markers` option on, so that moments of the session can be found again in the VOD. The marker is named after the moment it flags: the start or the end of the session, or the track that begins.
  """

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Playlist
  alias PremiereEcoute.Discography.Single
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.ListeningSessionWorker

  # Twitch limits marker descriptions to 140 characters
  @max_description 140

  @type track :: Album.Track.t() | Playlist.Track.t() | Single.t()

  @doc """
  Schedules a Twitch marker for the session, or does nothing when the session did not opt in.
  """
  @spec schedule(ListeningSession.t() | nil, :start | :stop | track()) :: :ok
  def schedule(%ListeningSession{user_id: user_id, id: session_id} = session, moment) do
    if ListeningSession.option(session, "twitch_markers", false) do
      ListeningSessionWorker.in_seconds(
        %{
          action: "create_twitch_marker",
          user_id: user_id,
          session_id: session_id,
          description: session |> description(moment) |> String.slice(0, @max_description)
        },
        0
      )
    end

    :ok
  end

  def schedule(_session, _moment), do: :ok

  defp description(session, :start) do
    case ListeningSession.title(session) do
      "" -> "Start"
      title -> "Start: #{title}"
    end
  end

  defp description(_session, :stop), do: "End"

  defp description(_session, %Album.Track{name: name, track_number: number}) when is_binary(name) and is_integer(number),
    do: "##{number} - #{name}"

  defp description(_session, %{name: name}) when is_binary(name), do: name
  defp description(_session, _track), do: ""
end
