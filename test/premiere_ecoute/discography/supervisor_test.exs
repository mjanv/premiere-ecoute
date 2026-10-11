defmodule PremiereEcoute.Discography.SupervisorTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias PremiereEcoute.Discography.Supervisor, as: DiscographySupervisor

  describe "async/2" do
    test "returns results in order" do
      assert [2, 4, 6] = DiscographySupervisor.async([1, 2, 3], &(&1 * 2))
    end

    test "drops crashed tasks without killing the caller" do
      log =
        capture_log(fn ->
          assert [1, 3] =
                   DiscographySupervisor.async([1, 2, 3], fn
                     2 -> raise "boom"
                     n -> n
                   end)
        end)

      assert log =~ "Discography task failed"
      assert Process.alive?(self())
    end
  end
end
