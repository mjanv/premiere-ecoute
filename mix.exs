defmodule PremiereEcoute.MixProject do
  use Mix.Project

  def project do
    [
      app: :premiere_ecoute,
      name: "Premiere Ecoute",
      version: "0.1.0",
      elixir: "~> 1.20",
      source_url: "https://github.com/mjanv/premiere-ecoute",
      homepage_url: "https://premiere-ecoute.fr/",
      elixirc_paths: elixirc_paths(Mix.env()),
      elixirc_options: [ignore_module_conflict: true],
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps(),
      compilers: [:boundary] ++ Mix.compilers(),
      test_coverage: [tool: ExCoveralls],
      dialyzer: [
        plt_add_apps: [:mix],
        list_unused_filters: true
      ],
      listeners: [Phoenix.CodeReloader],
      docs: [
        main: "readme",
        extras: ["README.md"] ++ Path.wildcard("docs/**/*.md"),
        groups_for_extras: [
          Doc: Path.wildcard("docs/*.md")
        ],
        groups_for_modules: groups_for_modules()
      ]
    ]
  end

  def application do
    [
      mod: {PremiereEcoute.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  def cli do
    [
      default_task: "phx.server",
      preferred_envs: [test: :test, "test.cover": :test, "test.watch": :test]
    ]
  end

  defp groups_for_modules do
    prefixes = [
      {"Backend", "PremiereEcoute"},
      {"Web", "PremiereEcouteWeb"},
      {"Core", "PremiereEcouteCore"},
      {"Mock", "PremiereEcouteMock"}
    ]

    subgroups =
      for {label, ns} <- prefixes do
        Path.wildcard("lib/**/*.ex")
        |> Enum.flat_map(fn path ->
          path
          |> File.read!()
          |> then(fn content -> Regex.scan(~r/^defmodule #{ns}\.([A-Z][A-Za-z0-9]+)/, content, multiline: true) end)
          |> Enum.map(fn [_, sub] -> sub end)
        end)
        |> Enum.uniq()
        |> Enum.sort()
        |> Enum.map(fn sub -> {"#{label} - #{sub}", ~r/^#{ns}\.#{sub}(\.|$)/} end)
      end

    catchalls =
      for {label, ns} <- prefixes do
        {String.to_atom(label), ~r/^#{ns}(\.|$)/}
      end

    List.flatten(subgroups) ++ catchalls ++ [Storybook: ~r/^Storybook(\.|$)/, Mix: ~r/^PremiereEcouteMix$/]
  end

  defp elixirc_paths(_), do: ["lib", "test/support"]

  defp deps do
    [
      # Web
      {:bandit, "~> 1.12"},
      {:phoenix, "~> 1.8"},
      {:phoenix_ecto, "~> 4.7"},
      {:phoenix_html, "~> 4.3"},
      {:phoenix_live_reload, "~> 1.7", only: :dev},
      {:phoenix_live_view, "~> 1.2"},
      {:phoenix_live_dashboard, "~> 0.9"},
      {:phoenix_storybook, "~> 1.5"},
      {:floki, "~> 0.38", only: :test},
      {:esbuild, "~> 0.10", runtime: Mix.env() == :dev},
      {:tailwind, "~> 0.5", runtime: Mix.env() == :dev},
      {:heroicons, github: "tailwindlabs/heroicons", tag: "v2.1.1", sparse: "optimized", app: false, compile: false, depth: 1},
      {:gettext, "~> 1.0", override: true},
      {:dns_cluster, "~> 0.3"},
      {:plug_content_security_policy, "~> 0.2"},
      {:cors_plug, "~> 3.0"},
      {:open_api_spex, "~> 3.22"},
      {:fun_with_flags, "~> 1.13"},
      {:fun_with_flags_ui, "~> 1.1"},
      {:vega_lite, "~> 0.1"},
      # Backend
      {:dotenvy, "~> 1.2"},
      {:boundary, "~> 0.11"},
      {:uuid, "~> 1.1"},
      {:timex, "~> 4.0"},
      {:ex_cldr, "~> 2.47"},
      {:ex_cldr_dates_times, "~> 2.25"},
      {:req, "~> 0.7"},
      {:websockex, "~> 0.5"},
      {:jason, "~> 1.4"},
      {:cachex, "~> 4.1"},
      {:bcrypt_elixir, "~> 4.0"},
      {:postgrex, "~> 0.22"},
      {:ecto_sql, "~> 3.14"},
      {:ecto_autoslug_field, "~> 3.1"},
      {:cloak_ecto, "~> 1.3"},
      {:eventstore, "~> 1.4"},
      {:scrivener_ecto, "~> 3.0"},
      {:boruta, "~> 2.3"},
      {:ueberauth, "~> 0.10"},
      {:ueberauth_twitch, "~> 0.2"},
      {:ueberauth_spotify, "~> 0.2"},
      {:nimble_publisher, "~> 2.0"},
      # mdex 0.16 needs a parser that phoenix_storybook 1.5.0 does not declare, so it no longer compiles
      {:mdex, "~> 0.15.3"},
      {:makeup_elixir, "~> 1.0"},
      {:makeup_erlang, "~> 1.1"},
      {:oban, "~> 2.24"},
      {:crontab, "~> 1.2"},
      {:oban_web, "~> 2.13"},
      {:swoosh, "~> 1.28"},
      {:resend, "~> 1.0.0-rc.3"},
      {:broadway, "~> 1.3"},
      {:xml_builder, "~> 2.4"},
      {:jose, "~> 1.11"},
      {:hammer, "~> 7.5"},
      {:decimal, "~> 3.1", override: true},
      {:stb_image, "~> 1.0"},
      # Data / Machine Learning
      {:instructor, "~> 0.1"},
      {:hermes_mcp, "~> 0.14"},
      {:bumblebee, "~> 0.8"},
      {:nx, "~> 1.0"},
      # ONNX runtime for the embedded Timestral forecaster on /jul (Hex 0.1.10 caps nx < 1.0; main allows it)
      {:ortex, github: "elixir-nx/ortex", ref: "57039814c49ee6dbc5b6bd41c80e05064e34ce2c"},
      {:exla, "~> 1.1"},
      {:explorer, "~> 0.13"},
      # Observability
      {:telemetry_metrics, "~> 1.2"},
      {:telemetry_poller, "~> 1.3"},
      {:prom_ex, "~> 1.12"},
      {:sentry, "~> 14.0"},
      {:posthog, "~> 2.16"},
      # Code quality
      {:credo, "~> 1.7", only: [:dev]},
      {:dialyxir, "~> 1.4", only: [:dev], runtime: false},
      # Audit
      {:mix_audit, "~> 2.1", only: [:dev, :test], runtime: false},
      {:sobelow, "~> 0.16", only: [:dev, :test], runtime: false},
      # Tests
      {:hammox, "~> 1.0", only: :test},
      {:excoveralls, "~> 0.18", only: :test},
      {:lazy_html, "~> 0.1.16", only: :test},
      {:bypass, "~> 2.1", only: :test},
      {:mix_test_watch, "~> 1.4", only: :test, runtime: false},
      # Development
      {:doctor, "~> 0.23", only: :dev},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false},
      {:tidewave, "~> 0.9", only: :dev},
      {:igniter, "~> 0.8", only: :dev}
    ]
  end

  @doc """
  Identity of the current checkout, so parallel git worktrees don't collide on database, ports or cookies.

  Called from config.exs and runtime.exs (never in prod). `.justfile` and the SessionStart hook repeat the same
  rules in shell: keep them in sync.

  - The original checkout (where `.git` is a directory) has no name: ports 4000/4001/4002, no suffix.
  - A linked worktree (where `.git` is a file) is named after its directory, or `PE_WORKTREE` if set. Its web
    port is `4000 + 10 * slot`, with the slot taken from the first 4 bytes of the name's MD5, modulo 90 (1..90), then the mock Twitch server and
    the test endpoint right after. Override the web port with `PE_PORT`.
  """
  def worktree do
    name =
      case System.get_env("PE_WORKTREE") do
        value when value in [nil, ""] -> if File.regular?(Path.join(__DIR__, ".git")), do: Path.basename(__DIR__)
        value -> value
      end

    name = name && name |> String.downcase() |> String.replace(~r/[^a-z0-9]+/, "_") |> String.trim("_") |> String.slice(0, 24)

    web_port =
      case System.get_env("PE_PORT") do
        value when value in [nil, ""] -> 4000 + 10 * if(name, do: slot(name), else: 0)
        value -> String.to_integer(value)
      end

    %{
      name: name,
      suffix: if(name, do: "_" <> name, else: ""),
      ports: [web: web_port, mock: web_port + 1, test: web_port + 2]
    }
  end

  defp slot(name) do
    <<n::32, _::binary>> = :crypto.hash(:md5, name)
    rem(n, 90) + 1
  end

  # A fresh git worktree has no _build, and compiling all dependencies takes ~5 minutes. Copy the original
  # checkout's compiled _build instead (`cp -a` keeps the priv symlinks; the app itself recompiles in ~20s).
  # First step of `mix setup`, which the SessionStart hook runs in a new worktree.
  defp seed_build(_args) do
    with true <- File.regular?(".git"),
         false <- File.dir?("_build"),
         {git_dir, 0} <- System.cmd("git", ["rev-parse", "--path-format=absolute", "--git-common-dir"]),
         source = Path.join(Path.dirname(String.trim(git_dir)), "_build"),
         true <- File.dir?(source) do
      System.cmd("cp", ["-a", source, "_build"])
    end

    :ok
  end

  defp aliases do
    [
      # Setup
      setup: [&seed_build/1, "deps.get", "ecto.setup", "assets.setup", "assets.build"],
      "ecto.setup": ["event_store.create", "ecto.create", "event_store.init", "ecto.migrate", "run priv/repo/seeds.exs"],
      "ecto.reset": ["event_store.drop", "ecto.drop", "ecto.setup"],
      "assets.setup": ["tailwind.install --if-missing", "esbuild.install --if-missing"],
      "assets.build": ["tailwind premiere_ecoute", "esbuild premiere_ecoute"],
      "assets.deploy": [
        "cmd npm install --prefix assets",
        "tailwind premiere_ecoute --minify",
        "esbuild premiere_ecoute --minify",
        "tailwind storybook --minify",
        "phx.digest"
      ],
      gettext: ["gettext.extract", "gettext.merge priv/gettext"],
      # Quality
      todo: ["credo --strict --only todo"],
      clean: [
        "format",
        "credo --strict --ignore todo",
        "compile --warnings-as-errors"
      ],
      quality: [
        "compile --warnings-as-errors",
        "format --check-formatted",
        "credo --strict --ignore todo",
        "dialyzer --format short",
        "doctor",
        "gettext.check"
      ],
      # Audit
      audit: [
        "sobelow --compact",
        "deps.audit",
        "hex.audit",
        "hex.outdated --within-requirements"
      ],
      # Tests
      test: [
        "event_store.drop --quiet",
        "event_store.create --quiet",
        "ecto.create --quiet",
        "event_store.init --quiet",
        "ecto.migrate --quiet",
        "test"
      ],
      "test.cover": [
        "event_store.drop --quiet",
        "ecto.create --quiet",
        "ecto.migrate --quiet",
        "coveralls.html",
        "cmd firefox cover/excoveralls.html"
      ],
      # API
      "openapi.gen": [
        "openapi.spec.json --spec PremiereEcouteWeb.ApiSpec --pretty --output priv/static/openapi.json",
        "cmd assets/node_modules/.bin/openapi-typescript priv/static/openapi.json -o assets/ts/api.d.ts"
      ],
      # Deployment
      doc: ["doctor", "docs --output priv/docs"],
      ready: ["format", "quality", "cmd mix test --color", "docs"],
      deploy: ["cmd fly deploy"],
      # CI/CD
      "ci.docs": ["docs --output doc"]
    ]
  end
end
