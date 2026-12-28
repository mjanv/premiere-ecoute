defmodule PremiereEcouteWeb.Layouts.RootTest do
  use PremiereEcouteWeb.ConnCase, async: false

  test "loads no script from another host", %{conn: conn} do
    html = conn |> get(~p"/legal/privacy") |> html_response(200)

    assert html |> LazyHTML.from_document() |> LazyHTML.query("script[src^='http'], script[src^='//']") |> Enum.empty?()
  end

  describe "PostHog" do
    setup do
      config = Application.get_all_env(:posthog)
      on_exit(fn -> Application.put_all_env(posthog: config) end)
      Application.put_env(:posthog, :api_key, "phc_test")
    end

    test "is not loaded, even with an API key", %{conn: conn} do
      refute conn |> get(~p"/legal/privacy") |> html_response(200) =~ "posthog"
    end

    test "is loaded once enabled", %{conn: conn} do
      Application.put_env(:posthog, :enable, true)

      assert conn |> get(~p"/legal/privacy") |> html_response(200) =~ "phc_test"
    end
  end
end
