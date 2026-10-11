defmodule PremiereEcoute.Application do
  @moduledoc """
  PremiereEcoute main OTP application

  Starts the supervision tree with mandatory services (web and backend) and optional services (mocks).
  """

  use Application

  use Boundary,
    top_level?: true,
    deps: [PremiereEcouteCore, PremiereEcoute, PremiereEcouteWeb, PremiereEcouteMock, PremiereEcouteMix, Storybook]

  @impl true
  def start(_type, _args) do
    mandatory = [
      {Task, &PremiereEcouteCore.Registry.init/0},
      {Phoenix.PubSub, name: PremiereEcoute.PubSub},
      PremiereEcoute.Presence,
      PremiereEcoute.Supervisor,
      PremiereEcouteWeb.Supervisor
    ]

    optionals =
      case Application.get_env(:premiere_ecoute, :environment) do
        :dev -> [PremiereEcouteMock.Supervisor]
        _ -> []
      end

    Supervisor.start_link(mandatory ++ optionals, strategy: :one_for_one, name: __MODULE__)
  end

  @impl true
  def config_change(changed, _new, removed) do
    PremiereEcouteWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
