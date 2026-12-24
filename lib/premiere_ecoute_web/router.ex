defmodule PremiereEcouteWeb.Router do
  @moduledoc """
  Application router.

  Defines HTTP routes and LiveView sessions with pipelines for browser/API/webhook requests, authentication requirements (viewer/streamer/admin), and integrates Oban dashboard, Storybook, LiveDashboard, and feature flags UI.
  """

  use PremiereEcouteWeb, :router

  import Oban.Web.Router
  import PhoenixStorybook.Router
  import PremiereEcouteWeb.UserAuth

  alias PremiereEcouteWeb.Plugs
  alias PremiereEcouteWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {PremiereEcouteWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug Plugs.ContentSecurityPolicy
    plug :fetch_current_scope_for_user
    plug Plugs.RenewTokens
    plug Plugs.SetLocale
  end

  pipeline :webhook do
    plug :accepts, ["json"]
    plug :fetch_session
  end

  # Podcast feed/audio and session feeds must not negotiate content (clients send arbitrary Accept
  # headers) — no `plug :accepts`, responses set their own content type / redirect.
  pipeline :podcast_public do
    plug Plugs.PodcastRateLimit
    plug :put_secure_browser_headers
  end

  # claude.ai calls from a few shared addresses, hence the room left by these limits.
  pipeline :oauth do
    plug Plugs.RateLimit, bucket: "oauth", limit: 300
    plug :accepts, ["json"]
  end

  # Registration is open to anyone and each call creates a client.
  pipeline :oauth_register do
    plug Plugs.RateLimit, bucket: "oauth_register", limit: 30
    plug :accepts, ["json"]
  end

  pipeline :mcp do
    plug Plugs.McpAuth
    plug Plugs.RateLimit, bucket: "mcp", limit: 120, by: :user
  end

  pipeline :api do
    plug :accepts, ["json"]
    plug OpenApiSpex.Plug.PutApiSpec, module: PremiereEcouteWeb.ApiSpec
  end

  # CORS is only needed for the Twitch extension iframe, which calls the browser
  # from twitch.tv. It is scoped to /api/extension rather than applied globally.
  pipeline :extension_api do
    plug CORSPlug, origin: "*"
    plug :accepts, ["json"]
    plug OpenApiSpex.Plug.PutApiSpec, module: PremiereEcouteWeb.ApiSpec
  end

  pipeline :api_auth do
    plug :accepts, ["json"]
    plug OpenApiSpex.Plug.PutApiSpec, module: PremiereEcouteWeb.ApiSpec
    plug PremiereEcouteWeb.Plugs.ApiAuth
  end

  pipeline :api_auth_optional do
    plug :accepts, ["json"]
    plug :fetch_session
    plug :fetch_current_scope_for_user
    plug OpenApiSpex.Plug.PutApiSpec, module: PremiereEcouteWeb.ApiSpec
    plug PremiereEcouteWeb.Plugs.ApiAuthOptional
  end

  pipeline :app do
    plug :accepts, ["html"]
    plug :put_secure_browser_headers
    plug :auth
  end

  defp auth(conn, _opts) do
    Plug.BasicAuth.basic_auth(conn, Application.get_env(:premiere_ecoute, :feature_flags))
  end

  scope "/" do
    storybook_assets()
  end

  # No pipeline: a health check needs neither a session nor a user, and must answer when they cannot be loaded.
  scope "/health", PremiereEcouteWeb do
    get "/", HealthController, :index
    get "/live", HealthController, :live
  end

  scope "/", PremiereEcouteWeb do
    pipe_through [:browser]

    get "/jul", JulController, :index
    get "/img", Images.ImageProxyController, :show
    oban_dashboard("/oban", resolver: PremiereEcouteWeb.ObanResolver)

    live_session :main, on_mount: [{UserAuth, :current_scope}] do
      live "/", HomepageLive, :index
      live "/playground", PlaygroundLive, :index
      live "/radio/:username", Radio.ViewerLive, :today
      live "/radio/:username/today", Radio.ViewerLive, :today
      live "/radio/:username/:date", Radio.ViewerLive, :index
    end

    pipe_through [:require_authenticated_user]

    live_session :home, on_mount: [{UserAuth, :viewer}] do
      live "/home", HomeLive, :index
    end

    live_session :debug, on_mount: [{UserAuth, :current_scope}] do
      live "/debug/spotify", SpotifyDebugLive, :index
    end
  end

  scope "/users", PremiereEcouteWeb.Accounts do
    pipe_through [:browser]

    live_session :current_user, on_mount: [{UserAuth, :current_scope}] do
      live "/log-in", UserLoginLive, :new
      live "/log-in/:token", UserConfirmationLive, :new
      live "/terms-acceptance", TermsAcceptanceLive, :index
    end

    delete "/log-out", UserSessionController, :delete
  end

  scope "/users", PremiereEcouteWeb.Accounts do
    pipe_through [:browser, Plugs.LoginRateLimit]

    post "/log-in", UserSessionController, :create
  end

  scope "/users", PremiereEcouteWeb.Accounts do
    pipe_through [:browser, :require_authenticated_user]

    live_session :users, on_mount: [{UserAuth, :current_scope}] do
      live "/settings", UserSettingsLive, :edit
      live "/settings/confirm-email/:token", UserSettingsLive, :confirm_email
      live "/account", AccountLive, :index
      live "/account/features", AccountFeaturesLive, :index
      live "/", UsersLive, :index
      live "/follows", FollowsLive, :index
      live "/:username", UserLive, :show
    end

    post "/update-password", UserSessionController, :update_password
  end

  scope "/", PremiereEcouteWeb.Billboards do
    pipe_through [:browser]

    live_session :public_billboard, on_mount: [{UserAuth, :current_scope}] do
      live "/billboard", BillboardLive, :index
      live "/billboards/:id/dashboard", DashboardLive, :show
      live "/billboards/:id/submission/new", SubmissionLive, :new
    end

    pipe_through [:require_authenticated_user]

    live_session :viewer_billboard, on_mount: [{UserAuth, :viewer}] do
      live "/billboards/submissions", SubmissionsLive, :index
    end

    live_session :streamer_billboard, on_mount: [{UserAuth, :streamer}] do
      live "/billboards", IndexLive, :index
      live "/billboards/new", NewLive, :new
      live "/billboards/:id", ShowLive, :show
    end
  end

  scope "/wantlist", PremiereEcouteWeb.Wantlist do
    pipe_through [:browser, :require_authenticated_user]

    live_session :wantlist, on_mount: [{UserAuth, :viewer}] do
      live "/", WantlistLive, :index
    end
  end

  scope "/wrapped", PremiereEcouteWeb.Wrapped do
    pipe_through [:browser, :require_authenticated_user]

    get "/song.mp3", SongController, :show
  end

  scope "/wrapped", PremiereEcouteWeb.Wrapped do
    pipe_through [:browser]

    get "/:year/s/:share_token/card.svg", ShareCardController, :show

    live_session :wrapped_shared, on_mount: [{UserAuth, :current_scope}] do
      live "/:year/preview", WrappedLive, :preview
      live "/:year/s/:share_token", WrappedLive, :shared
    end

    pipe_through [:require_authenticated_user]

    # Its own session: coming from a shared recap reloads the page, so that a visitor is sent to log in and brought back
    live_session :wrapped, on_mount: [{UserAuth, :viewer}] do
      live "/:year", WrappedLive, :own
      live "/:year/streamers/:username", StreamerLive, :show
    end
  end

  scope "/playlists", PremiereEcouteWeb.Playlists do
    pipe_through [:browser, :require_authenticated_user]

    live_session :playlists, on_mount: [{UserAuth, :viewer}] do
      live "/", LibraryLive, :index
      live "/workflows", WorkflowsLive, :index
      live "/automations", Automations.IndexLive, :index
      live "/automations/new", Automations.FormLive, :new
      live "/automations/:id", Automations.ShowLive, :show
      live "/automations/:id/edit", Automations.FormLive, :edit
      live "/:id/submit", SubmissionLive, :new
      live "/:id", PlaylistLive, :show
    end
  end

  scope "/chat", PremiereEcouteWeb.Chat do
    pipe_through [:browser]

    live_session :chat_overlays, on_mount: [{UserAuth, :current_scope}] do
      live "/overlay/:username", HashtagBannerLive, :show
    end
  end

  scope "/collections", PremiereEcouteWeb.Collections do
    pipe_through [:browser]

    live_session :collections_overlay, on_mount: [{UserAuth, :current_scope}] do
      live "/overlay/:username", CollectionOverlayLive, :show
    end

    pipe_through [:require_authenticated_user]

    live_session :collections, on_mount: [{UserAuth, :streamer}] do
      live "/", CollectionSessionsLive, :index
      live "/new", CollectionSessionNewLive, :new
      live "/:id", CollectionSessionLive, :show
    end
  end

  scope "/festivals", PremiereEcouteWeb.Festivals do
    pipe_through [:browser, :require_authenticated_user]

    live_session :festivals, on_mount: [{UserAuth, :streamer}] do
      live "/new", PosterLive, :index
    end
  end

  scope "/podcasts", PremiereEcouteWeb.Podcasts do
    pipe_through [:podcast_public]

    get "/shows/:id/cover", CoverController, :show
    get "/:username/:show_slug/feed.xml", FeedController, :show
    get "/:username/:show_slug/episodes/:guid/audio", AudioController, :show
  end

  scope "/studio/podcasts", PremiereEcouteWeb.Podcasts.Studio do
    pipe_through [:browser, :require_authenticated_user]

    live_session :podcasts_studio, on_mount: [{UserAuth, :streamer}] do
      live "/", ShowsLive, :index
      live "/new", ShowFormLive, :new
      live "/:id", ShowDashboardLive, :show
      live "/:id/edit", ShowFormLive, :edit
      live "/:show_id/episodes/new", EpisodeFormLive, :new
      live "/:show_id/episodes/:id/edit", EpisodeFormLive, :edit
    end
  end

  scope "/podcasts", PremiereEcouteWeb.Podcasts do
    pipe_through [:browser]

    live_session :podcasts_public, on_mount: [{UserAuth, :current_scope}] do
      live "/:username", ShowsLive, :index
      live "/:username/:show_slug", ShowLive, :show
      live "/:username/:show_slug/episodes/:guid", EpisodeLive, :show
    end
  end

  # Before /sessions/:username/:share_token, so feed.xml does not match it.
  scope "/sessions", PremiereEcouteWeb.Sessions do
    pipe_through [:podcast_public]

    get "/feed.xml", FeedController, :index
    get "/:username/feed.xml", FeedController, :show
    get "/:username/planning.ics", PlanningCalendarController, :show
  end

  scope "/sessions", PremiereEcouteWeb.Sessions do
    pipe_through [:browser]

    live_session :sessions_overlays, on_mount: [{UserAuth, :current_scope}] do
      live "/overlay/:username", OverlayLive, :show
      live "/overlay/:username/clip", ClipOverlayLive, :show
    end

    live_session :sessions_retrospective, on_mount: [{UserAuth, :current_scope}] do
      # Public or not depending on the session, which the page checks
      scope "/" do
        pipe_through [:remember_page]

        live "/:username/:share_token/retrospective", RetrospectiveLive, :show
      end
    end

    # Shared by streamers before the page was renamed
    get "/:username/pick", BacklogRedirectController, :show

    live_session :backlog_submissions, on_mount: [{UserAuth, :current_scope}] do
      live "/:username/backlog", BacklogSubmissionLive, :new
    end

    scope "/" do
      pipe_through [:require_authenticated_user]

      live_session :streamer_retrospective, on_mount: [{UserAuth, :streamer}] do
        live "/retrospective", Retrospective.StreamerLive, :index
      end

      live_session :sessions_streamer, on_mount: [{UserAuth, :streamer}] do
        live "/", SessionsLive, :index
        live "/new", SessionSelectionLive, :index
        live "/:share_token/dashboard", DashboardLive, :show
        live "/backlog", BacklogLive, :index
        live "/backlog/planning", PlanningLive, :index
      end
    end

    # After /sessions/backlog/planning, which it would match
    live_session :public_planning, on_mount: [{UserAuth, :current_scope}] do
      live "/:username/planning", PublicPlanningLive, :index
    end

    pipe_through [:require_authenticated_user]

    # viewer_retrospective merged into sessions_viewer (same :viewer on_mount) so
    # SessionLive -> Retrospective.VotesLive/TopsLive navigates in-process instead of full reload.
    live_session :sessions_viewer, on_mount: [{UserAuth, :viewer}] do
      live "/retrospective/votes", Retrospective.VotesLive, :index
      live "/retrospective/tops", Retrospective.TopsLive, :index
      live "/:username/:share_token", SessionLive, :show
    end
  end

  scope "/agenda", PremiereEcouteWeb.Agenda do
    pipe_through [:browser, :require_authenticated_user]

    get "/:id/sign-in", SignInController, :show
  end

  # One live session, so moving between the calendar, a sale and the form needs no page reload.
  # SaleFormLive requires a logged-in user in its own on_mount.
  scope "/agenda", PremiereEcouteWeb.Agenda do
    pipe_through [:browser]

    live_session :agenda_overlay, on_mount: [{UserAuth, :current_scope}] do
      live "/overlay/:username", OverlayLive, :show
    end

    live_session :agenda, on_mount: [{UserAuth, :current_scope}] do
      live "/", AgendaLive, :index

      # Before /:id, so /new does not match it.
      scope "/" do
        pipe_through [:require_authenticated_user]

        live "/new", SaleFormLive, :new
        live "/:id/edit", SaleFormLive, :edit
      end

      live "/:id", SaleLive, :show
    end
  end

  scope "/discography", PremiereEcouteWeb.Discography do
    pipe_through [:browser]

    live_session :discography_pages, on_mount: [{UserAuth, :current_scope}] do
      live "/", DiscographyLive, :index
      live "/albums", AlbumsLive, :index
      live "/albums/:slug", AlbumLive, :show
      live "/singles", SinglesLive, :index
      live "/singles/:slug", SingleLive, :show
      live "/artists", ArtistsLive, :index
      live "/artists/:slug", ArtistLive, :show
    end
  end

  scope "/admin", PremiereEcouteWeb.Admin do
    pipe_through [:browser]

    live_session :donations_overlay, on_mount: [{UserAuth, :current_scope}] do
      live "/donations/overlay", Donations.OverlayLive, :index
    end

    pipe_through [:require_authenticated_user]

    live_session :admin, on_mount: [{UserAuth, :admin}] do
      live "/", AdminLive, :index
      live "/analytics", AdminAnalyticsLive, :index
      live "/events", AdminEventsLive, :index
      live "/users", AdminUsersLive, :index
      live "/users/:id", AdminUserLive, :show
      live "/albums", AdminAlbumsLive, :index
      live "/artists", AdminArtistsLive, :index
      live "/reviews", AdminReviewsLive, :index
      live "/sessions", AdminSessionsLive, :index
      live "/billboards", AdminBillboardsLive, :index
      live "/podcasts", PodcastsLive, :index
      live "/donations", Donations.DonationsLive, :index
      live "/donations/goals/:id", Donations.GoalLive, :show
      live "/broadcast", AdminBroadcastLive, :index
      live "/wrapped", AdminWrappedLive, :index

      scope "/", alias: false do
        live "/wrapped/:year/:id", PremiereEcouteWeb.Wrapped.WrappedLive, :admin
      end
    end

    post "/impersonation", ImpersonationController, :create
    delete "/impersonation", ImpersonationController, :delete
  end

  scope "/auth", PremiereEcouteWeb.Accounts do
    pipe_through [:browser]

    get "/:provider", AuthController, :request
    get "/:provider/callback", AuthController, :callback
    get "/:provider/complete", AuthController, :complete
  end

  scope "/api" do
    pipe_through :api_auth_optional

    get "/openapi", PremiereEcouteWeb.Api.SpecController, :show
    get "/swaggerui", OpenApiSpex.Plug.SwaggerUI, path: "/api/openapi"
  end

  scope "/api/user", PremiereEcouteWeb.Api.User do
    pipe_through :api_auth

    get "/status", StatusController, :index
    get "/profile", ProfileController, :show
    patch "/profile", ProfileController, :update
  end

  scope "/api/session", PremiereEcouteWeb.Api.Session do
    pipe_through :api_auth

    get "/", DashboardController, :show
    post "/start", DashboardController, :start
    post "/stop", DashboardController, :stop
    post "/next", DashboardController, :next
    post "/previous", DashboardController, :previous

    post "/vote", VoteController, :create
  end

  scope "/api/collection", PremiereEcouteWeb.Api.Collection do
    pipe_through :api_auth

    get "/", DashboardController, :show
    post "/start", DashboardController, :start
    post "/vote/open", DashboardController, :open_vote
    post "/vote/close", DashboardController, :close_vote
    post "/decide", DashboardController, :decide
    post "/complete", DashboardController, :complete
    post "/vote", VoteController, :create
  end

  scope "/api/wantlist", PremiereEcouteWeb.Api.Wantlist do
    pipe_through :api_auth

    get "/", WantlistController, :show
    post "/tracks/current", TrackController, :create
    delete "/items/:id", ItemController, :delete
  end

  scope "/api/backlog", PremiereEcouteWeb.Api.Backlog do
    pipe_through :api_auth

    get "/", ItemController, :index
    post "/", ItemController, :create
    patch "/:id", ItemController, :update
    delete "/:id", ItemController, :delete
  end

  scope "/api/extension", PremiereEcouteWeb.Api.Extension do
    pipe_through :extension_api

    get "/tracks/current/:broadcaster_id", WidgetController, :current_track
    post "/tracks/like", WidgetController, :like_track
  end

  scope "/webhooks", PremiereEcouteWeb.Webhooks do
    pipe_through [:webhook]

    post "/twitch", TwitchController, :handle
    post "/twilio", TwilioController, :handle
    post "/buymeacoffee", BuyMeACoffeeController, :handle
    post "/kofi", KofiController, :handle
  end

  scope "/changelog", PremiereEcouteWeb.Changelog do
    pipe_through :browser

    live_session :changelog, on_mount: [{UserAuth, :current_scope}] do
      live "/", ChangelogLive, :index
      live "/:id", ChangelogLive, :show
    end
  end

  scope "/docs", PremiereEcouteWeb.Docs do
    pipe_through :browser

    live_session :docs, on_mount: [{UserAuth, :current_scope}] do
      live "/mcp", McpLive
    end
  end

  scope "/legal", PremiereEcouteWeb.Legal do
    pipe_through :browser

    live_session :legal, on_mount: [{UserAuth, :current_scope}] do
      live "/privacy", LegalLive, :privacy
      live "/cookies", LegalLive, :cookies
      live "/terms", LegalLive, :terms
      live "/podcast", LegalLive, :podcast_policy
      live "/contact", LegalLive, :contact
    end
  end

  scope "/twitch", PremiereEcouteWeb.Twitch do
    pipe_through [:browser]

    live_session :twitch,
      on_mount: [{UserAuth, :require_authenticated}, {PremiereEcouteWeb.Twitch.HistoryAccess, :authorize}] do
      live "/history", HistoryLive, :index
      live "/history/:id", HistoryViewLive, :show
      live "/history/:id/follows", History.FollowsLive, :show
      live "/history/:id/messages/search", History.MessagesSearchLive, :show
      live "/history/:id/messages", History.MessagesLive, :show
      live "/history/:id/minutes", History.MinutesLive, :show
      live "/history/:id/subscriptions", History.SubscriptionsLive, :show
      live "/history/:id/bits", History.BitsLive, :show
      live "/history/:id/games", History.GamesLive, :show
      live "/history/:id/ads", History.AdsLive, :show
      live "/history/:id/emotes", History.EmotesLive, :show
    end
  end

  scope "/feature-flags" do
    pipe_through [:app]

    forward "/", FunWithFlags.UI.Router, namespace: "feature-flags"
  end

  scope "/mcp" do
    pipe_through [:mcp]

    forward "/", Hermes.Server.Transport.StreamableHTTP.Plug, server: PremiereEcouteWeb.Mcp.Server
  end

  # Boruta OAuth authorization server fronting the MCP connector flow (see
  # PremiereEcouteWeb.Mcp.Server.authenticate/2 for the Bearer-token validation side).
  # `/oauth/authorize` needs the user's browser session (login + consent screen), so it runs
  # through :browser + :require_authenticated_user; the other endpoints are stateless JSON/REST
  # and run through :oauth.
  scope "/oauth", PremiereEcouteWeb.Oauth do
    pipe_through [:browser, :require_authenticated_user]

    get "/authorize", AuthorizeController, :authorize
    post "/authorize", AuthorizeController, :authorize
  end

  scope "/oauth", PremiereEcouteWeb.Oauth do
    pipe_through [:oauth_register]

    post "/register", RegistrationController, :create
  end

  scope "/oauth", PremiereEcouteWeb.Oauth do
    pipe_through [:oauth]

    post "/token", TokenController, :token
    post "/revoke", RevokeController, :revoke
    post "/introspect", IntrospectController, :introspect
  end

  scope "/.well-known", PremiereEcouteWeb.Oauth do
    pipe_through [:oauth]

    get "/oauth-authorization-server", DiscoveryController, :show
    get "/oauth-protected-resource", ProtectedResourceController, :show
  end

  if Application.compile_env(:premiere_ecoute, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/" do
      pipe_through [:browser]

      live_dashboard("/dashboard", metrics: PremiereEcouteWeb.Telemetry)
      live_storybook("/storybook", backend_module: PremiereEcouteWeb.Storybook)
      forward("/mailbox", Plug.Swoosh.MailboxPreview)
      live("/audio", PremiereEcouteWeb.Models.AudioLive)
      live("/dev/wrapped/:year", PremiereEcouteWeb.Wrapped.WrappedLive, :demo)
      get("/dev/demos", PremiereEcouteWeb.Dev.DemoController, :index)
      get("/dev/demos/:name", PremiereEcouteWeb.Dev.DemoController, :show)
    end
  end
end
