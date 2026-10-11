defmodule PremiereEcoute.Twitch.Workers.UploadedHistoryPrunerTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Twitch.History
  alias PremiereEcoute.Twitch.Workers.UploadedHistoryPruner

  test "deletes histories older than the retention and keeps recent ones" do
    user_id = System.unique_integer([:positive])
    source = Path.join(System.tmp_dir!(), "pruner-#{user_id}.zip")
    File.write!(source, "x")

    {:ok, old_id} = History.store(user_id, source)
    {:ok, new_id} = History.store(user_id, source)
    File.rm(source)
    on_exit(fn -> File.rm(History.file_path(user_id, new_id)) end)

    File.touch!(History.file_path(user_id, old_id), System.os_time(:second) - 8 * 86_400)

    assert :ok = perform_job(UploadedHistoryPruner, %{})

    refute History.exists?(user_id, old_id)
    assert History.exists?(user_id, new_id)
  end
end
