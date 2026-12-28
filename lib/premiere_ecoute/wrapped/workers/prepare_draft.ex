defmodule PremiereEcoute.Wrapped.Workers.PrepareDraft do
  @moduledoc """
  Computes the Wrapped of one viewer without account for a year, ahead of their first login.
  """

  use PremiereEcouteCore.Worker, queue: :wrapped, max_attempts: 3

  alias PremiereEcoute.Wrapped.Services.PrepareDrafts

  @impl true
  def perform(%Oban.Job{args: %{"viewer_id" => viewer_id, "year" => year}}) do
    with {:ok, _draft} <- PrepareDrafts.prepare(viewer_id, year), do: :ok
  end
end
