defmodule PremiereEcoute.Discography.Supervisor do
  @moduledoc false

  use PremiereEcouteCore.Supervisor,
    children: [
      {Task.Supervisor, name: PremiereEcoute.Discography.TaskSupervisor}
    ]

  require Logger

  @doc """
  Maps `function` over `enumerable` in supervised, unlinked tasks and returns the results of those that succeeded.

  A task that crashes or exceeds 30 seconds is killed and logged, without affecting the caller or sibling tasks.
  """
  @spec async(Enumerable.t(), (term() -> term())) :: [term()]
  def async(enumerable, function) do
    PremiereEcoute.Discography.TaskSupervisor
    |> Task.Supervisor.async_stream_nolink(enumerable, function, timeout: 30_000, on_timeout: :kill_task)
    |> Enum.flat_map(fn
      {:ok, result} ->
        [result]

      {:exit, reason} ->
        Logger.warning("Discography task failed: #{inspect(reason)}")
        []
    end)
  end
end
