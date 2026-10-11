defmodule PremiereEcoute.Repo.Supervisor do
  @moduledoc """
  Repositories subservice.
  """

  use PremiereEcouteCore.Supervisor,
    children: [
      PremiereEcoute.Repo,
      PremiereEcoute.Repo.Vault
    ]
end
