import Config

config :premiere_ecoute,
  environment: config_env(),
  user_agent: "PremiereEcoute/1.0 (maxime.janvier@gmail.com)",
  ecto_repos: [PremiereEcoute.Repo],
  event_stores: [PremiereEcoute.Events.Store],
  generators: [timestamp_type: :utc_datetime],
  handlers: [
    PremiereEcoute.Sessions.ListeningSession.CommandHandler,
    PremiereEcoute.Sessions.ListeningSession.EventHandler,
    PremiereEcoute.Sessions.Scores.CommandHandler,
    PremiereEcoute.Collections.CollectionSession.CommandHandler,
    PremiereEcoute.Collections.CollectionSession.EventHandler
  ]

config :premiere_ecoute, :scopes,
  user: [
    default: true,
    module: PremiereEcoute.Accounts.Scope,
    assign_key: :current_scope,
    access_path: [:user, :id],
    schema_key: :user_id,
    schema_type: :id,
    schema_table: :users,
    test_data_fixture: PremiereEcoute.AccountsFixtures,
    test_login_helper: :register_and_log_in_user
  ]

config :premiere_ecoute, PremiereEcoute.Accounts,
  bot: "maxime.janvier+premiereecoute@gmail.com",
  admins: ["lanfeust313"],
  bots: ["premiereecoutebot"],
  streamers: ["bebealc8"]

# Boruta acts as the OAuth 2.1 authorization server fronting the MCP endpoint
# (claude.ai custom connectors) — see lib/premiere_ecoute_web/oauth and docs/guides/development.md
config :boruta, Boruta.Oauth,
  repo: PremiereEcoute.Repo,
  contexts: [
    resource_owners: PremiereEcouteWeb.Oauth.ResourceOwners
  ]

config :premiere_ecoute, PremiereEcoute.Apis,
  twitch: [
    api: PremiereEcoute.Apis.Streaming.TwitchApi,
    urls: [
      api: "https://api.twitch.tv/helix",
      accounts: "https://id.twitch.tv/oauth2"
    ]
  ],
  spotify: [
    api: PremiereEcoute.Apis.MusicProvider.SpotifyApi.Facade,
    urls: [
      api: "https://api.spotify.com/v1",
      accounts: "https://accounts.spotify.com/api"
    ]
  ],
  deezer: [
    api: PremiereEcoute.Apis.MusicProvider.DeezerApi,
    urls: [
      api: "https://api.deezer.com/"
    ]
  ],
  tidal: [
    api: PremiereEcoute.Apis.MusicProvider.TidalApi,
    urls: [
      api: "https://openapi.tidal.com/v2",
      accounts: "https://auth.tidal.com/v1"
    ]
  ],
  frankfurter: [
    api: PremiereEcoute.Apis.Payments.FrankfurterApi,
    urls: [
      api: "https://api.frankfurter.app"
    ]
  ],
  discord: [
    api: PremiereEcoute.Apis.DiscordApi,
    urls: [
      api: "https://discord.com/api/v10"
    ],
    channels: [
      notifications: "your_channel_id_here",
      announcements: "your_channel_id_here"
    ]
  ],
  buymeacoffee: [
    api: PremiereEcoute.Apis.Payments.BuyMeACoffeeApi,
    urls: [
      api: "https://developers.buymeacoffee.com"
    ]
  ],
  youtube: [
    api: PremiereEcoute.Apis.Video.YoutubeApi,
    urls: [
      api: "https://www.googleapis.com/youtube/v3"
    ]
  ],
  genius: [
    api: PremiereEcoute.Apis.MusicMetadata.GeniusApi,
    urls: [
      api: "https://api.genius.com"
    ]
  ],
  musicbrainz: [
    api: PremiereEcoute.Apis.MusicMetadata.MusicBrainzApi,
    urls: [
      api: "https://musicbrainz.org/ws/2"
    ]
  ],
  wikipedia: [
    api: PremiereEcoute.Apis.MusicMetadata.WikipediaApi,
    urls: [
      api: "https://en.wikipedia.org/w",
      rest: "https://en.wikipedia.org/api/rest_v1"
    ]
  ]

config :premiere_ecoute, PremiereEcoute.Sessions, vote_cooldown: 30

config :premiere_ecoute, PremiereEcoute.Festivals, model: PremiereEcoute.Festivals.Models.Static

config :premiere_ecoute, PremiereEcouteWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: PremiereEcouteWeb.Errors.ErrorHTML, json: PremiereEcouteWeb.Errors.ErrorJSON],
    layout: false
  ],
  pubsub_server: PremiereEcoute.PubSub,
  live_view: [signing_salt: "6RkVNFmy"]

config :premiere_ecoute, PremiereEcoute.Repo, adapter: Ecto.Adapters.Postgres

config :premiere_ecoute, PremiereEcoute.Events.Store,
  column_data_type: "jsonb",
  serializer: EventStore.JsonbSerializer,
  types: EventStore.PostgresTypes

config :premiere_ecoute, PremiereEcoute.Sessions.Services.ReplayVideo,
  interval_hours: 24,
  max_iterations: 7

config :premiere_ecoute, Oban,
  prefix: "oban",
  repo: PremiereEcoute.Repo,
  engine: Oban.Engines.Basic,
  notifier: Oban.Notifiers.Postgres,
  queues: [
    sessions: 1,
    twitch: 1,
    spotify: 1,
    radio: 1,
    automations: 5,
    notifications: 1,
    discography: 1,
    emails: 1,
    podcasts: 1,
    uploads: 1,
    wrapped: 1
  ],
  plugins: [
    {Oban.Plugins.Lifeline, rescue_after: :timer.minutes(5)},
    {Oban.Plugins.Pruner, max_age: _7_days = 604_800},
    Oban.Plugins.Reindexer,
    {Oban.Plugins.Cron,
     crontab: [
       {"@reboot", PremiereEcoute.Accounts.Workers.SubscribeStreamEvents},
       {"0 0,12 * * *", PremiereEcoute.Radio.Workers.CleanupOldTracks},
       # {"0 2 * * *", PremiereEcoute.Radio.Workers.SyncRadioDiscographyWorker},
       {"0 * * * *", PremiereEcoute.Sessions.Backlog.Workers.FindPlannedAlbum},
       {"0 3 * * *", PremiereEcoute.Notifications.Workers.NotificationPruner},
       {"0 3 * * *", PremiereEcoute.Playlists.Automations.Workers.HistoryPrunerWorker},
       {"30 3 * * *", PremiereEcoute.Twitch.Workers.UploadedHistoryPruner}
       # Off during the Wrapped beta: testers get their recap when they open it
       # {"0 4 * * *", PremiereEcoute.Wrapped.Workers.ScheduleRecaps}
     ]}
  ]

# sound: play Deezer 30 s previews behind the cards (on in production only, see prod.exs)
# autoplay: move to the next card when one has played; off, the viewer taps through the cards
# min_albums: albums a viewer must have voted on during the year to get a Wrapped
config :premiere_ecoute, PremiereEcoute.Wrapped,
  sound: false,
  autoplay: false,
  min_albums: 2

# streamers: Twitch identifiers of those whose retrospective has the cards of their Music Friday (flonflon)
config :premiere_ecoute, PremiereEcoute.Wrapped.MusicFriday, streamers: ["468884133"]

config :premiere_ecoute, PremiereEcoute.Telemetry.PromEx,
  disabled: false,
  manual_metrics_start_delay: :no_delay,
  drop_metrics_groups: [],
  grafana: :disabled,
  metrics_server: :disabled

config :premiere_ecoute, PremiereEcoute.Gettext,
  locales: ~w(en fr it pt),
  default_locale: "en"

config :premiere_ecoute, PremiereEcoute.Accounts.Mailer, adapter: Resend.Swoosh.Adapter

config :esbuild,
  version: "0.17.11",
  premiere_ecoute: [
    args:
      ~w(js/app.js js/storybook.js js/pcm-processor.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/*),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]

config :tailwind,
  version: "4.0.9",
  premiere_ecoute: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
      --config=assets/tailwind.config.js
    ),
    cd: Path.expand("..", __DIR__)
  ],
  storybook: [
    args: ~w(
      --input=css/storybook.css
      --output=../priv/static/assets/storybook.css
      --config=assets/tailwind.config.js
    ),
    cd: Path.expand("../assets", __DIR__)
  ]

# Analytics are off: no script, cookie or event. Set `enable: true` to turn them back on, after updating
# the privacy and cookies policies (priv/legal), which state that there are none.
config :posthog,
  enable: false,
  api_url: "https://eu.i.posthog.com",
  api_key: System.get_env("POSTHOG_API_KEY"),
  test_mode: config_env() in [:test]

config :sentry,
  environment_name: Mix.env(),
  enable_source_code_context: true,
  root_source_code_paths: [File.cwd!()]

config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

config :phoenix, :json_library, Jason
config :phoenix, :logger, false

config :mime, :types, %{
  "text/event-stream" => ["sse"]
}

config :instructor,
  adapter: Instructor.Adapters.OpenAI

config :ueberauth, Ueberauth,
  providers: [
    twitch:
      {Ueberauth.Strategy.Twitch,
       [
         default_scope:
           "user:read:email user:read:chat user:write:chat user:bot channel:manage:polls channel:read:polls channel:bot moderator:manage:announcement"
       ]},
    spotify:
      {Ueberauth.Strategy.Spotify,
       [
         default_scope:
           "user-read-private user-read-email user-read-playback-state user-modify-playback-state user-read-currently-playing playlist-read-private playlist-read-collaborative playlist-modify-public playlist-modify-private"
       ]}
  ]

config :swoosh, :api_client, Swoosh.ApiClient.Req

config :tesla, disable_deprecated_builder_warning: true

config :fun_with_flags, :cache_bust_notifications, enabled: false

config :fun_with_flags, :persistence,
  adapter: FunWithFlags.Store.Persistent.Ecto,
  repo: PremiereEcoute.Repo,
  ecto_table_name: "feature_flags",
  ecto_primary_key_type: :id

# Identity of the git worktree (see PremiereEcoute.MixProject.worktree/0). Compile time, since each worktree has its own _build.
worktree =
  if config_env() == :prod,
    do: %{name: nil, suffix: "", ports: [web: 4000, mock: 4001]},
    else: PremiereEcoute.MixProject.worktree()

config :premiere_ecoute, :worktree, worktree.name
config :premiere_ecoute, :ports, worktree.ports

import_config "#{config_env()}.exs"
