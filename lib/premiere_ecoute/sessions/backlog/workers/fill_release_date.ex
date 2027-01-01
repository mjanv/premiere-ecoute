defmodule PremiereEcoute.Sessions.Backlog.Workers.FillReleaseDate do
  @moduledoc """
  Reads on Spotify the release date of an entry that was added before the backlog kept it.

  Its jobs are started once, by a migration. The entries added since have their date from the start.
  """

  use PremiereEcouteCore.Worker, queue: :spotify, max_attempts: 5

  alias PremiereEcoute.Apis
  alias PremiereEcoute.Sessions.Backlog

  @impl true
  def perform(%Oban.Job{args: %{"user_id" => user_id, "entry_id" => entry_id}}) do
    with {:ok, %{album_id: album_id, release_date: nil}} when is_binary(album_id) <- Backlog.get_entry(user_id, entry_id),
         {:ok, %{release_date: %Date{} = date}} <- Apis.spotify().get_album(album_id),
         {:ok, _entry} <- Backlog.update_entry(user_id, entry_id, %{release_date: date}) do
      :ok
    else
      {:error, :not_found} -> :ok
      {:error, reason} -> {:error, reason}
      {:ok, _nothing_to_fill} -> :ok
    end
  end
end
