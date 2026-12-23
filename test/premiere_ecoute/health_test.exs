defmodule PremiereEcoute.HealthTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias PremiereEcoute.Health

  describe "check/2" do
    test "passes when every check passes" do
      assert Health.check(a: fn -> :ok end, b: fn -> :ok end) == {:pass, %{a: :pass, b: :pass}}
    end

    test "fails when one check returns an error, and logs the reason" do
      log =
        capture_log(fn ->
          assert Health.check(a: fn -> :ok end, b: fn -> {:error, :boom} end) == {:fail, %{a: :pass, b: :fail}}
        end)

      assert log =~ "Health check b failed: :boom"
    end

    test "fails when a check raises or exits" do
      checks = [a: fn -> raise "boom" end, b: fn -> exit(:noproc) end, c: fn -> :ok end]

      assert Health.check(checks) == {:fail, %{a: :fail, b: :fail, c: :pass}}
    end

    test "fails when a check takes longer than the timeout" do
      checks = [a: fn -> Process.sleep(:infinity) end, b: fn -> :ok end]

      assert Health.check(checks, 20) == {:fail, %{a: :fail, b: :pass}}
    end
  end
end
