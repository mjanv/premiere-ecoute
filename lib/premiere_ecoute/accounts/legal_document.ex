defmodule PremiereEcoute.Accounts.LegalDocument do
  @moduledoc """
  Legal document struct.

  Represents legal documents like privacy policy, cookies, and terms with versioning, language, and content loaded via NimblePublisher.

  Each second-level heading of the body gets an anchor and an entry in `toc`, the table of contents.
  """

  @enforce_keys [:id, :version, :date, :language, :title, :body]
  defstruct [:id, :version, :date, :language, :title, :body, toc: []]

  @type t :: %__MODULE__{
          id: String.t(),
          version: String.t(),
          date: String.t(),
          language: String.t(),
          title: String.t(),
          body: String.t(),
          toc: [{anchor :: String.t(), title :: String.t()}]
        }

  @heading ~r/<h2>(.+?)<\/h2>/

  @doc """
  Builds a legal document struct from a filename, attributes, and body content.
  """
  @spec build(String.t(), map(), String.t()) :: t()
  def build(filename, attrs, body) do
    [id] = filename |> Path.rootname() |> Path.split() |> Enum.take(-1)
    toc = for [_, title] <- Regex.scan(@heading, body), do: {anchor(title), title}
    body = Regex.replace(@heading, body, fn _, title -> ~s(<h2 id="#{anchor(title)}">#{title}</h2>) end)

    struct!(__MODULE__, [id: id, body: body, toc: toc] ++ Map.to_list(attrs))
  end

  # "3. Durée de conservation" -> "duree-de-conservation": without the number, links survive a renumbering
  defp anchor(title) do
    title
    |> String.normalize(:nfd)
    |> String.replace(~r/\p{Mn}/u, "")
    |> String.downcase()
    |> String.replace(~r/^\d+\.|[^a-z0-9]+/, "-")
    |> String.replace(~r/-+/, "-")
    |> String.trim("-")
  end
end
