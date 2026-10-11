defmodule PremiereEcouteWeb.Billboards.SubmissionLiveTest do
  use PremiereEcouteWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import PremiereEcoute.AccountsFixtures

  alias PremiereEcoute.Billboards
  alias PremiereEcoute.Billboards.Billboard

  setup do
    start_supervised(PremiereEcoute.Apis.RateLimit.RateLimiter)
    user = user_fixture()

    {:ok, billboard} =
      Billboards.create_billboard(%Billboard{title: "Rate limited", submissions: [], status: :active, user_id: user.id})

    {:ok, billboard, token} = Billboards.add_submission(billboard, "https://open.spotify.com/playlist/abc123", "viewer")

    %{billboard: billboard, token: token}
  end

  describe "delete_submission" do
    test "deletes with the right token", %{conn: conn, billboard: billboard, token: token} do
      {:ok, lv, _html} = live(conn, ~p"/billboards/#{billboard.billboard_id}/submission/new")

      html = lv |> form("form[phx-submit=delete_submission]", %{"deletion_token" => token}) |> render_submit()

      assert html =~ "successfully removed"
    end

    test "blocks repeated wrong guesses, even when the right token comes next", %{conn: conn, billboard: billboard, token: token} do
      {:ok, lv, _html} = live(conn, ~p"/billboards/#{billboard.billboard_id}/submission/new")

      for i <- 1..5 do
        html = lv |> form("form[phx-submit=delete_submission]", %{"deletion_token" => "wrong-#{i}"}) |> render_submit()
        assert html =~ "Invalid deletion code"
      end

      html = lv |> form("form[phx-submit=delete_submission]", %{"deletion_token" => token}) |> render_submit()

      assert html =~ "Too many attempts"
      assert [_] = Billboards.get_billboard(billboard.billboard_id).submissions
    end
  end
end
