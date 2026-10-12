defmodule PremiereEcouteWeb.Endpoint do
  @moduledoc """
  Phoenix application endpoint.

  Configures HTTP server with LiveView sockets, static file serving, CORS for extension API, session management, development tools (live reload, code reloader), telemetry with PromEx, and Twitch webhook HMAC validation.
  """

  use Phoenix.Endpoint, otp_app: :premiere_ecoute

  @session_options [
    store: :cookie,
    # Cookies are shared across ports on localhost, so a worktree gets its own cookie name.
    key: "_premiere_ecoute_key" <> if(wt = Application.compile_env(:premiere_ecoute, :worktree), do: "_" <> wt, else: ""),
    signing_salt: "vXxdxPUJ",
    same_site: "Lax"
  ]

  socket "/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [session: @session_options]],
    longpoll: [connect_info: [session: @session_options]]

  socket "/socket", PremiereEcouteWeb.UserSocket,
    websocket: true,
    longpoll: false

  # Desktop player. Native clients send no Origin header, authentication is the OAuth access token in `X-Access-Token`.
  socket "/player", PremiereEcouteWeb.Player.Socket,
    websocket: [connect_info: [:x_headers], max_frame_size: 65_536],
    longpoll: false

  plug Plug.Static,
    at: "/",
    from: :premiere_ecoute,
    gzip: not code_reloading?,
    only: PremiereEcouteWeb.static_paths()

  if Code.ensure_loaded?(Tidewave) do
    plug Tidewave, toolbar: false
  end

  if code_reloading? do
    socket "/phoenix/live_reload/socket", Phoenix.LiveReloader.Socket
    plug Phoenix.LiveReloader
    plug Phoenix.CodeReloader
    plug Phoenix.Ecto.CheckRepoStatus, otp_app: :premiere_ecoute
  end

  plug Phoenix.LiveDashboard.RequestLogger,
    param_key: "request_logger",
    cookie_key: "request_logger"

  plug Plug.RequestId
  plug PremiereEcouteWeb.Plugs.ClientIp
  plug PromEx.Plug, prom_ex_module: PremiereEcoute.Telemetry.PromEx
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug PremiereEcouteWeb.Plugs.TwitchHmacValidator
  plug PremiereEcouteWeb.Plugs.BuyMeACoffeeHmacValidator

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library(),
    # 5MB — comfortably above any JSON webhook/API payload while limiting the
    # amplification surface on unauthenticated endpoints. Microphone audio and
    # podcast uploads travel over the LiveView socket, which is dispatched before
    # this plug and enforces its own limits — they do not pass through here.
    length: 5_000_000,
    file_length: 5_000_000

  plug Plug.MethodOverride
  plug PremiereEcouteWeb.Plugs.StashMethod
  plug Plug.Head
  plug PremiereEcouteWeb.Plugs.CanonicalHost
  plug Plug.Session, @session_options

  plug PremiereEcouteWeb.Router
end
