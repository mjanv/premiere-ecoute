defmodule PremiereEcouteWeb.Static.Legal do
  @moduledoc """
  Legal document publisher.

  Publishes legal documents from markdown files using NimblePublisher, providing access to terms of service, privacy policy, and other legal content.

  The French documents, in `priv/legal/`, are the reference. `priv/legal/en/` holds their English translations, which must carry the same version.
  """

  use NimblePublisher,
    build: PremiereEcoute.Accounts.LegalDocument,
    from: Application.app_dir(:premiere_ecoute, "priv/legal/**/*.md"),
    as: :documents,
    highlighters: [:makeup_elixir, :makeup_erlang]

  alias PremiereEcoute.Accounts.LegalDocument

  @doc """
  Returns all legal documents.

  Retrieves the complete list of legal documents parsed from markdown files at compile time.
  """
  @spec documents() :: [LegalDocument.t()]
  def documents, do: @documents

  @doc """
  Retrieves a legal document by its ID, in French unless another language is asked for.

  Falls back to the French document when there is no translation, and returns nil if the ID is unknown.
  """
  @spec document(atom(), String.t()) :: LegalDocument.t() | nil
  def document(id, language \\ "fr") do
    id = Atom.to_string(id)

    Enum.find(documents(), &(&1.id == id and &1.language == language)) ||
      Enum.find(documents(), &(&1.id == id and &1.language == "fr"))
  end
end
