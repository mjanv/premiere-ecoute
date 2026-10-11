defmodule PremiereEcoute.Sessions.ListeningSessionWorkerUniquenessTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Sessions.ListeningSessionWorker

  test "chat message jobs of different streamers do not dedupe each other" do
    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, a} = ListeningSessionWorker.now(%{action: "send_instructions", user_id: 1})
      {:ok, b} = ListeningSessionWorker.now(%{action: "send_instructions", user_id: 2})
      {:ok, c} = ListeningSessionWorker.now(%{action: "send_instructions", user_id: 1})

      refute a.conflict?
      refute b.conflict?
      assert c.conflict?
    end)
  end

  test "a close job is not suppressed by a recently completed close" do
    Oban.Testing.with_testing_mode(:manual, fn ->
      args = %{action: "close", session_id: 10, user_id: 1}
      {:ok, first} = ListeningSessionWorker.now(args)
      Repo.update_all(Ecto.Query.where(Oban.Job, id: ^first.id), [set: [state: "completed"]], prefix: "oban")

      {:ok, second} = ListeningSessionWorker.now(args)
      refute second.conflict?
    end)
  end
end
