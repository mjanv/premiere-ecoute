defmodule PremiereEcoute.Health do
  @moduledoc """
  Readiness of the application.

  Checks only what the application cannot work without: a fully started supervision tree, the database, the event store and the job queues. Third-party APIs (Twitch, Spotify...) are left out on purpose, since a failed check rolls back a deployment.
  """

  require Logger

  alias PremiereEcoute.Events.Store
  alias PremiereEcoute.Repo

  @type status :: :pass | :fail
  @type checks :: [{atom(), (-> :ok | {:error, term()})}]

  @timeout 2_000

  @doc """
  Runs the checks concurrently and returns the overall status with the status of each check.

  A check that returns an error, raises, exits or exceeds the timeout fails. Reasons are logged and not returned, as the result is public.
  """
  @spec check(checks(), timeout()) :: {status(), %{atom() => status()}}
  def check(checks \\ default_checks(), timeout \\ @timeout) do
    results =
      checks
      |> Task.async_stream(fn {_name, check} -> run(check) end,
        max_concurrency: max(length(checks), 1),
        timeout: timeout,
        on_timeout: :kill_task
      )
      |> Enum.zip_with(checks, fn result, {name, _check} -> {name, status(name, result)} end)
      |> Map.new()

    {if(Enum.all?(results, fn {_name, status} -> status == :pass end), do: :pass, else: :fail), results}
  end

  defp default_checks do
    [application: &application/0, database: &database/0, event_store: &event_store/0, oban: &oban/0]
  end

  defp run(check) do
    check.()
  rescue
    error -> {:error, error}
  catch
    kind, reason -> {:error, {kind, reason}}
  end

  defp status(_name, {:ok, :ok}), do: :pass
  defp status(name, {:ok, {:error, reason}}), do: fail(name, reason)
  defp status(name, {:exit, reason}), do: fail(name, reason)

  defp fail(name, reason) do
    Logger.warning("Health check #{name} failed: #{inspect(reason)}")
    :fail
  end

  # The endpoint accepts requests before the whole tree is up. An application is listed only once it is.
  defp application do
    if List.keymember?(Application.started_applications(), :premiere_ecoute, 0), do: :ok, else: {:error, :not_started}
  end

  # Borrowing a connection sends no query: the pool pings its idle connections by itself and drops the dead ones.
  defp database, do: Repo.checkout(fn -> :ok end, timeout: @timeout)

  # EventStore has no public checkout. Its pool is registered under the name of the store followed by Postgrex.
  defp event_store, do: DBConnection.run(Module.concat(Store, Postgrex), fn _conn -> :ok end, timeout: @timeout)

  defp oban do
    expected = length(Oban.config().queues)

    case length(Oban.check_all_queues()) do
      ^expected -> :ok
      running -> {:error, {:missing_queues, expected - running}}
    end
  end
end
