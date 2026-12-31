import Config
import Dotenvy

source!([
  Path.absname(".env", "."),
  Path.absname(".env.#{config_env()}", "."),
  System.get_env()
])

config :premiere_ecoute, PremiereEcouteWeb.Endpoint, server: env!("PHX_SERVER", :boolean, false)

config :premiere_ecoute,
  spotify_client_id: env!("SPOTIFY_CLIENT_ID"),
  spotify_client_secret: env!("SPOTIFY_CLIENT_SECRET"),
  spotify_redirect_uri: env!("SPOTIFY_REDIRECT_URI"),
  twitch_client_id: env!("TWITCH_CLIENT_ID"),
  twitch_client_secret: env!("TWITCH_CLIENT_SECRET"),
  twitch_redirect_uri: env!("TWITCH_REDIRECT_URI"),
  twitch_webhook_callback_url: env!("TWITCH_WEBHOOK_CALLBACK_URL"),
  twitch_webhook_secret: env!("TWITCH_WEBHOOK_SECRET"),
  twitch_extension_secret: env!("TWITCH_EXTENSION_SECRET"),
  discord_bot_token: env!("DISCORD_BOT_TOKEN"),
  buymeacoffee_api_key: env!("BUYMEACOFFEE_API_KEY"),
  buymeacoffee_webhook_secret: env!("BUYMEACOFFEE_WEBHOOK_SECRET", :string, nil),
  kofi_username: env!("KOFI_USERNAME", :string?, nil),
  kofi_webhook_token: env!("KOFI_WEBHOOK_TOKEN", :string?, nil),
  youtube_data_api_key: env!("YOUTUBE_DATA_API_V3_KEY"),
  genius_access_token: env!("GENIUS_ACCESS_TOKEN"),
  tidal_client_id: env!("TIDAL_CLIENT_ID"),
  tidal_client_secret: env!("TIDAL_CLIENT_SECRET")

config :premiere_ecoute, :feature_flags,
  username: env!("AUTH_USERNAME"),
  password: env!("AUTH_PASSWORD")

# Git worktree identity (see PremiereEcoute.MixProject.worktree/0): own database, ports and storage prefix per worktree.
worktree =
  if config_env() == :prod,
    do: %{name: nil, suffix: "", ports: [web: 4000, mock: 4001]},
    else: PremiereEcoute.MixProject.worktree()

database =
  env!("POSTGRES_DATABASE", :string, "premiere_ecoute_#{config_env()}") <>
    worktree.suffix <> if(config_env() == :test, do: System.get_env("MIX_TEST_PARTITION", ""), else: "")

if config_env() == :dev do
  web_url = "http://localhost:#{worktree.ports[:web]}"

  config :premiere_ecoute, :ports, worktree.ports
  config :boruta, Boruta.Oauth, issuer: web_url
  config :premiere_ecoute, PremiereEcouteWeb.Endpoint, http: [ip: {127, 0, 0, 1}, port: worktree.ports[:web]]
  config :premiere_ecoute, PremiereEcoute.Apis, twitch: [urls: [api: "http://localhost:#{worktree.ports[:mock]}"]]
  config :premiere_ecoute, PremiereEcoute.Podcasts.Storage, key_prefix: worktree.name, public_base_url: web_url <> "/uploads"
end

if config_env() == :test do
  config :boruta, Boruta.Oauth, issuer: "http://localhost:#{worktree.ports[:test]}"
  config :premiere_ecoute, PremiereEcouteWeb.Endpoint, http: [ip: {127, 0, 0, 1}, port: worktree.ports[:test]]
end

config :premiere_ecoute, PremiereEcoute.Repo,
  schema: "public",
  database: database,
  username: env!("POSTGRES_USERNAME"),
  password: env!("POSTGRES_PASSWORD"),
  hostname: env!("POSTGRES_HOSTNAME"),
  socket_options: if(env!("ECTO_IPV6", :string, nil) in ~w(true 1), do: [:inet6], else: [])

config :premiere_ecoute, PremiereEcoute.Events.Store,
  schema: "event_store",
  database: database,
  username: env!("POSTGRES_USERNAME"),
  password: env!("POSTGRES_PASSWORD"),
  hostname: env!("POSTGRES_HOSTNAME"),
  socket_options: if(env!("ECTO_IPV6", :string, nil) in ~w(true 1), do: [:inet6], else: [])

config :premiere_ecoute, PremiereEcoute.Repo.Vault,
  ciphers: [
    default: {
      Cloak.Ciphers.AES.GCM,
      # generate a key with Base.encode64(:crypto.strong_rand_bytes(32))
      tag: "AES.GCM.V1", key: Base.decode64!(env!("POSTGRES_ENCRYPTION_KEY", :string)), iv_length: 12
    }
  ]

config :premiere_ecoute, PremiereEcoute.Accounts.Mailer, api_key: env!("RESEND_API_KEY")

config :premiere_ecoute, :mistral, api_key: env!("MISTRAL_API_KEY", :string, "")

config :ueberauth, Ueberauth.Strategy.Twitch.OAuth,
  client_id: env!("TWITCH_CLIENT_ID"),
  client_secret: env!("TWITCH_CLIENT_SECRET")

config :ueberauth, Ueberauth.Strategy.Spotify.OAuth,
  client_id: env!("SPOTIFY_CLIENT_ID"),
  client_secret: env!("SPOTIFY_CLIENT_SECRET")

config :instructor,
  openai: [api_key: env!("OPENAI_API_KEY")]

config :sentry, dsn: env!("SENTRY_DSN")

config :posthog, api_key: env!("POSTHOG_API_KEY", :string, nil)

if config_env() == :prod do
  # config :premiere_ecoute, :dns_cluster_query, env!("DNS_CLUSTER_QUERY")

  config :premiere_ecoute, PremiereEcouteWeb.Endpoint,
    url: [host: env!("PHX_HOST"), port: 443, scheme: "https"],
    http: [
      ip: {0, 0, 0, 0},
      port: env!("PORT", :integer, 4000)
    ],
    secret_key_base: env!("SECRET_KEY_BASE"),
    check_origin: [
      "//#{env!("PHX_HOST")}",
      "//www.#{env!("PHX_HOST")}"
    ]

  config :boruta, Boruta.Oauth, issuer: "https://#{env!("PHX_HOST")}"

  config :premiere_ecoute, PremiereEcoute.Telemetry.PromEx,
    manual_metrics_start_delay: :no_delay,
    grafana: [
      host: env!("GRAFANA_HOST", :string, "https://mjanv.grafana.net/"),
      auth_token: env!("GRAFANA_API_TOKEN", :string?),
      upload_dashboards_on_start: true,
      folder_name: "Premiere Ecoute",
      annotate_app_lifecycle: true
    ]

  # Podcasts: store audio/cover in SeaweedFS via its Filer HTTP API. Audio/cover are streamed
  # through Phoenix (the Filer stays private), so no public base URL is needed.
  config :premiere_ecoute, PremiereEcoute.Podcasts.Storage, adapter: PremiereEcoute.Podcasts.Storage.Seaweed

  config :premiere_ecoute, PremiereEcoute.Podcasts.Storage.Seaweed,
    filer_url: env!("SEAWEEDFS_FILER_URL", :string, "http://127.0.0.1:8888")
end
