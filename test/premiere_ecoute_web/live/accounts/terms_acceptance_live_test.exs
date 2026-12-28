defmodule PremiereEcouteWeb.Accounts.TermsAcceptanceLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Accounts.User.Consent
  alias PremiereEcouteWeb.Static.Legal

  describe "mount/3" do
    test "redirects home when there is no pending Twitch authentication", %{conn: conn} do
      assert {:error, {:redirect, %{to: "/", flash: flash}}} = live(conn, ~p"/users/terms-acceptance")
      assert flash["error"] == "Authentication session expired"
    end

    test "redirects home when the pending Twitch authentication is nil", %{conn: conn} do
      conn = init_test_session(conn, %{"pending_twitch_auth" => nil})

      assert {:error, {:redirect, %{to: "/"}}} = live(conn, ~p"/users/terms-acceptance")
    end

    test "renders the legal documents when a Twitch authentication is pending", %{conn: conn} do
      conn = init_test_session(conn, %{"pending_twitch_auth" => %{auth_data: %{}, timestamp: System.system_time(:second)}})

      assert {:ok, _view, _html} = live(conn, ~p"/users/terms-acceptance")
    end
  end

  describe "accept_terms" do
    setup %{conn: conn} do
      auth_data = %{
        user_id: "441903922",
        email: "newcomer@example.com",
        username: "newcomer",
        display_name: "Newcomer",
        broadcaster_type: "",
        access_token: "access",
        refresh_token: "refresh",
        expires_in: 3600
      }

      {:ok, conn: init_test_session(conn, %{pending_twitch_auth: %{auth_data: auth_data}})}
    end

    test "only asks to accept the terms of use, and links to the policies", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/users/terms-acceptance")

      assert [_] = html |> LazyHTML.from_document() |> LazyHTML.query("input[type=checkbox]") |> Enum.to_list()
      assert has_element?(view, "a[href='/legal/privacy']")
      assert has_element?(view, "a[href='/legal/cookies']")
    end

    test "goes on with the registration once the terms are accepted", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/users/terms-acceptance")

      view |> element("form") |> render_submit(%{"consent" => %{"terms" => "true"}})

      assert_redirect(view, "/auth/twitch/complete?terms=true")
    end

    test "does not go on without the terms", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/users/terms-acceptance")

      view |> element("form") |> render_submit(%{})

      refute_redirected(view, "/auth/twitch/complete?terms=true")
      assert has_element?(view, "input[name='consent[terms]'][required]")
    end

    test "the registration records the accepted version of the terms, and only them", %{conn: conn} do
      conn = get(conn, ~p"/auth/twitch/complete?terms=true")

      assert redirected_to(conn) == ~p"/home"

      user = User.get_user_by_email("newcomer@example.com")
      version = Legal.document(:terms).version

      assert [%Consent{document: :terms, version: ^version, accepted: true}] = Consent.all(user_id: user.id)
    end
  end
end
