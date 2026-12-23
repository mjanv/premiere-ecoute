defmodule PremiereEcoute do
  @moduledoc """
  PremiereEcoute domain layer public API.

  Exposes core business modules (Apis, Accounts, Playlists, Sessions, etc.) and provides delegation to the underlying command and event infrastructure.
  """

  use Boundary,
    deps: [PremiereEcouteCore],
    exports: [
      {Apis, except: []},
      {Automations, except: []},
      {Analytics, except: []},
      {Accounts, except: []},
      {Agenda, except: []},
      {Billboard, except: []},
      {Collections, except: []},
      {Commands, except: []},
      {Discography, except: []},
      {Donations, except: []},
      {Events, except: []},
      {Extension, except: []},
      {Festivals, except: []},
      Health,
      {Models, except: []},
      {Notifications, except: []},
      {Playlists, except: []},
      {Podcasts, except: []},
      {Radio, except: []},
      {Sessions, except: []},
      {Telemetry, except: []},
      {Twitch, except: []},
      {Wantlists, except: []},
      {Wrapped, except: []},
      PubSub,
      Presence,
      Repo,
      DataCase,
      ExplorerCase
    ]

  alias PremiereEcoute.Accounts.Mailer
  alias PremiereEcoute.Events.Store
  alias PremiereEcouteCore.CommandBus

  @version Mix.Project.config()[:version]
  @commit System.cmd("git", ["rev-parse", "--short", "HEAD"], stderr_to_stdout: true) |> elem(0) |> String.trim()

  # Recompiles this module when the commit changes, otherwise a cached build keeps reporting an old version.
  @doc false
  @spec __mix_recompile__?() :: boolean()
  def __mix_recompile__? do
    {commit, _} = System.cmd("git", ["rev-parse", "--short", "HEAD"], stderr_to_stdout: true)
    String.trim(commit) != @commit
  end

  @doc "Apply a command to the command bus"
  @spec apply(struct()) :: term()
  def apply(command), do: CommandBus.impl().apply(command)

  defdelegate paginate(stream, opts), to: Store

  @doc "Returns mailer"
  @spec mailer() :: atom()
  def mailer, do: Mailer.impl()

  @doc "Returns the full version string in the format version-commit."
  @spec version() :: String.t()
  def version, do: Enum.join([@version, @commit], "-")

  @doc "Returns the upload directory"
  @spec uploads_dir() :: String.t()
  def uploads_dir, do: Path.join([:code.priv_dir(:premiere_ecoute), "uploads"])

  @doc """
  Returns the absolute path to a specific uploaded file by ID.
  """
  @spec file_path(binary()) :: String.t()
  def file_path(id) when is_binary(id) do
    Path.join(uploads_dir(), "#{id}.zip")
  end
end
