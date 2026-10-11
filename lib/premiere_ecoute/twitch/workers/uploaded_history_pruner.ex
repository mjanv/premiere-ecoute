defmodule PremiereEcoute.Twitch.Workers.UploadedHistoryPruner do
  @moduledoc "Daily Oban cron job that deletes uploaded Twitch history exports older than 7 days."

  use Oban.Worker, queue: :uploads, max_attempts: 1

  alias PremiereEcoute.Twitch.History

  @retention_days 7

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    History.delete_before(DateTime.add(DateTime.utc_now(), -@retention_days, :day))
    :ok
  end
end
