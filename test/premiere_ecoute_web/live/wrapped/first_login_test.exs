defmodule PremiereEcouteWeb.Wrapped.FirstLoginTest do
  # Same Twitch ids and albums as the other Wrapped tests: run together, their transactions deadlock on the unique indexes
  use PremiereEcouteWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import PremiereEcoute.Wrapped.WrappedFixtures

  alias PremiereEcoute.Wrapped
  alias PremiereEcoute.Wrapped.Services.PrepareDrafts
  alias PremiereEcoute.Wrapped.Workers.ComputeRecap

  @year Date.utc_today().year

  setup do
    stub_covers()
    PremiereEcouteCore.FeatureFlag.enable(:wrapped)
    streamer = user_fixture(%{role: :streamer})
    for n <- 1..2, do: listened(streamer, n, ["8"], voted_at: DateTime.add(DateTime.utc_now(:second), -60))
    {:ok, _draft} = PrepareDrafts.prepare("viewer1", @year)

    {:ok, user: user_fixture(%{twitch: %{user_id: "viewer1"}})}
  end

  test "plays the Wrapped prepared before the account existed, from the first render", %{conn: conn, user: user} do
    Oban.Testing.with_testing_mode(:manual, fn ->
      conn = conn |> log_in_user(user) |> get(~p"/wrapped/#{@year}")

      assert html_response(conn, 200) =~ "year_in_music"
      {:ok, _lv, html} = live(conn)
      assert html =~ "year_in_music"
      assert %{cards: [_ | _]} = Wrapped.get_recap(user, @year)
      refute_enqueued worker: ComputeRecap, args: %{"user_id" => user.id}
    end)
  end
end
