defmodule PremiereEcoute.Playlists.Automations.AutomationUniquenessTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Playlists.Automations.Automation
  alias PremiereEcoute.Playlists.Automations.AutomationRun
  alias PremiereEcoute.Playlists.Automations.Services.AutomationScheduling
  alias PremiereEcoute.Playlists.Automations.Workers.AutomationRunWorker

  defp recurring(user) do
    {:ok, a} = Automation.insert(user, %{name: "R", schedule: :recurring, cron_expression: "0 9 * * *", steps: []})
    a
  end

  test "scheduling twice keeps a single pending scheduled job" do
    automation = recurring(user_fixture())

    Oban.Testing.with_testing_mode(:manual, fn ->
      AutomationScheduling.schedule(automation)
      AutomationScheduling.schedule(automation)

      assert [_] = all_enqueued(worker: AutomationRunWorker, args: %{"automation_id" => automation.id})
    end)
  end

  test "run_now does not conflict with the scheduled job" do
    automation = recurring(user_fixture())

    Oban.Testing.with_testing_mode(:manual, fn ->
      AutomationScheduling.schedule(automation)
      assert {:ok, %{conflict?: false}} = AutomationScheduling.run_now(automation)
      assert length(all_enqueued(worker: AutomationRunWorker)) == 2
    end)
  end

  test "a manual run does not schedule another job and records a manual trigger" do
    automation = recurring(user_fixture())

    Oban.Testing.with_testing_mode(:manual, fn ->
      assert :ok = perform_job(AutomationRunWorker, %{automation_id: automation.id, manual: true})
      refute_enqueued(worker: AutomationRunWorker)
    end)

    assert [%{trigger: :manual}] = AutomationRun.list_for_automation(automation)
  end

  test "a manual run of a :once automation leaves it enabled" do
    {:ok, automation} = Automation.insert(user_fixture(), %{name: "O", schedule: :once, steps: []})

    assert :ok = perform_job(AutomationRunWorker, %{automation_id: automation.id, manual: true})
    assert Repo.get(Automation, automation.id).enabled
  end

  test "a scheduled run of a disabled automation does nothing" do
    {:ok, automation} = Automation.insert(user_fixture(), %{name: "D", schedule: :manual, steps: []})
    {:ok, automation} = Automation.update(automation, %{enabled: false})

    assert :ok = perform_job(AutomationRunWorker, %{automation_id: automation.id, manual: false})
    assert [] = AutomationRun.list_for_automation(automation)
  end
end
