defmodule PremiereEcoute.Supervisor do
  @moduledoc """
  Premiere Ecoute backend service

  Starts subservices for telemetry, database, event store, accounts, external APIs, billboards, and sessions.
  """

  use PremiereEcouteCore.Supervisor,
    children: [
      PremiereEcoute.Telemetry.Supervisor,
      PremiereEcoute.Repo.Supervisor,
      PremiereEcoute.Events.Supervisor,
      PremiereEcoute.Accounts.Supervisor,
      PremiereEcoute.Apis.Supervisor,
      PremiereEcoute.Billboards.Supervisor,
      PremiereEcoute.Sessions.Supervisor,
      PremiereEcoute.Collections.Supervisor,
      PremiereEcoute.Models.Supervisor,
      PremiereEcoute.Radio.EventHandler,
      PremiereEcoute.Discography.Supervisor,
      {Oban, Application.fetch_env!(:premiere_ecoute, Oban)}
    ],
    optionals: [PremiereEcoute.Wrapped.Subscriber]
end
