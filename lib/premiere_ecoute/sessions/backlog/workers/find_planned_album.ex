defmodule PremiereEcoute.Sessions.Backlog.Workers.FindPlannedAlbum do
  @moduledoc """
  Looks on Spotify, at 6 AM for their streamer, for the albums planned that day that were not out when they were added.

  Run each hour without arguments, it starts a search for each entry of the streamers for whom it is 6 AM. A search gives its album to
  the entry only when there is no doubt: otherwise the entry is marked as to find, and the streamer chooses. A failure of Spotify is tried
  again and marks nothing.
  """

  # Shorter than the hour between two runs, or the second would be a duplicate of the first
  use PremiereEcouteCore.Worker, queue: :spotify, max_attempts: 5, unique: [period: 1800]

  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.Backlog.Services.AlbumMatch

  @impl true
  def perform(%Oban.Job{args: %{"user_id" => user_id, "entry_id" => entry_id}}) do
    case Backlog.get_entry(user_id, entry_id) do
      {:ok, %{album_id: nil} = entry} -> find(entry)
      _ -> :ok
    end
  end

  def perform(%Oban.Job{}) do
    DateTime.utc_now()
    |> Backlog.due_for_search()
    |> Enum.each(&now(%{user_id: &1.user_id, entry_id: &1.id}))
  end

  # Without a title there is always a doubt
  defp find(%{name: nil} = entry), do: to_find(entry)

  defp find(entry) do
    with {:ok, albums} <- AlbumMatch.candidates(entry),
         {:ok, album} <- AlbumMatch.exact(entry, albums),
         {:ok, _entry} <- Backlog.link_album(entry.user_id, entry.id, album) do
      :ok
    else
      :none -> to_find(entry)
      {:error, reason} -> {:error, reason}
    end
  end

  defp to_find(entry) do
    with {:ok, _entry} <- Backlog.mark_to_find(entry), do: :ok
  end
end
