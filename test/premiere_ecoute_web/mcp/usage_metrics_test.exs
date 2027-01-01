defmodule PremiereEcouteWeb.Mcp.UsageMetricsTest do
  # Telemetry handlers are global: other tests emit the same events.
  use PremiereEcouteWeb.ConnCase, async: false

  import PremiereEcoute.AccountsFixtures

  alias Boruta.Ecto.Admin
  alias Hermes.Server.Frame
  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Apis.RateLimit.RateLimiter
  alias PremiereEcouteWeb.Mcp.Server
  alias PremiereEcouteWeb.Plugs.RateLimit

  @request [:premiere_ecoute, :mcp, :request]
  @registration [:premiere_ecoute, :oauth, :registration]
  @authorization [:premiere_ecoute, :oauth, :authorization]
  @disconnection [:premiere_ecoute, :oauth, :disconnection]
  @rate_limited [:premiere_ecoute, :http, :rate_limited]

  setup do
    ref =
      :telemetry_test.attach_event_handlers(self(), [@request, @registration, @authorization, @disconnection, @rate_limited])

    on_exit(fn -> :telemetry.detach(ref) end)
    %{ref: ref}
  end

  defp call(method, params, user) do
    frame = if user, do: Frame.assign(Frame.new(), :current_user, user), else: Frame.new()
    Server.handle_request(%{"method" => method, "params" => params}, frame)
  end

  describe "MCP requests" do
    test "records the tool, the outcome and the duration", %{ref: ref} do
      call("tools/call", %{"name" => "search_artists", "arguments" => %{"name" => "nobody"}}, user_fixture())

      assert_received {@request, ^ref, %{duration: duration}, %{method: "tools/call", name: "search_artists", outcome: :ok}}
      assert is_integer(duration) and duration >= 0
    end

    test "tells a tool that answers with an error from a success", %{ref: ref} do
      call("tools/call", %{"name" => "get_album", "arguments" => %{"album_id" => 0}}, user_fixture())

      assert_received {@request, ^ref, _, %{name: "get_album", outcome: :tool_error}}
    end

    test "records resources by uri", %{ref: ref} do
      call("resources/read", %{"uri" => "user://me/wantlist"}, user_fixture())

      assert_received {@request, ^ref, _, %{method: "resources/read", name: "user://me/wantlist", outcome: :ok}}
    end

    test "never uses a name the server does not know as a label", %{ref: ref} do
      call("tools/call", %{"name" => "anything-a-client-sends", "arguments" => %{}}, user_fixture())

      assert_received {@request, ^ref, _, %{name: "unknown", outcome: :error}}
    end

    test "records a call without a user", %{ref: ref} do
      call("tools/call", %{"name" => "search_artists"}, nil)

      assert_received {@request, ^ref, _, %{name: "search_artists", outcome: :unauthorized}}
    end
  end

  describe "OAuth activity" do
    test "records registrations and rejections", %{ref: ref} do
      post(build_conn(), ~p"/oauth/register", %{"redirect_uris" => ["https://claude.ai/cb"]})
      post(build_conn(), ~p"/oauth/register", %{"redirect_uris" => ["http://phish.example/cb"]})

      assert_received {@registration, ^ref, _, %{result: :registered}}
      assert_received {@registration, ^ref, _, %{result: :rejected}}
    end

    test "records approvals, denials and disconnections", %{ref: ref, conn: conn} do
      %{conn: conn, user: user} = register_and_log_in_user(%{conn: conn})
      {:ok, client} = Admin.create_client(%{name: "App", redirect_uris: ["https://claude.ai/cb"], pkce: true})

      query = %{
        "response_type" => "code",
        "client_id" => client.id,
        "redirect_uri" => "https://claude.ai/cb",
        "scope" => "mcp",
        "state" => "xyz",
        "code_challenge" => Base.url_encode64(:crypto.hash(:sha256, "verifier"), padding: false),
        "code_challenge_method" => "S256"
      }

      post(conn, ~p"/oauth/authorize?#{query}", %{"approved" => "true"})
      post(conn, ~p"/oauth/authorize?#{query}", %{"approved" => "false"})
      Accounts.disconnect_app(user, client.id)

      assert_received {@authorization, ^ref, _, %{decision: :approved}}
      assert_received {@authorization, ^ref, _, %{decision: :denied}}
      assert_received {@disconnection, ^ref, _, _}
    end

    test "records rate limit rejections", %{ref: ref} do
      start_supervised!(RateLimiter)
      bucket = "metrics-#{System.unique_integer([:positive])}"
      opts = RateLimit.init(bucket: bucket, limit: 1)
      for _ <- 1..2, do: RateLimit.call(build_conn(), opts)

      assert_received {@rate_limited, ^ref, _, %{bucket: ^bucket}}
    end
  end
end
