defmodule PremiereEcoute.Changelog.Entry do
  @moduledoc """
  Changelog entry: one month of user-facing changes.

  Built from a `priv/changelog/YYYY-MM.md` file whose body is a list of bullets:

      * [Feature][Streamer][Viewer] **Short title** - One or two sentences.

  Each bullet carries exactly one kind (`Feature`, `Improvement`, `Fix`) and at least one
  audience (`Streamer`, `Viewer`), in any order. A malformed bullet raises at compile time.

  Lines indented under a bullet are its optional details: markdown rendered to HTML, opened
  in a modal on the page. Images (`![alt](/images/changelog/x.png)`) and raw HTML such as
  `<video>` are allowed.
  """

  defmodule Item do
    @moduledoc """
    One change within a month, with its kind and the audiences it concerns.
    """

    @type kind :: :feature | :improvement | :fix
    @type audience :: :streamer | :viewer

    @type t :: %__MODULE__{
            id: String.t(),
            kind: kind(),
            audiences: [audience()],
            title: String.t(),
            text: String.t(),
            details: String.t() | nil
          }

    @enforce_keys [:id, :kind, :audiences, :title, :text]
    defstruct [:id, :kind, :audiences, :title, :text, details: nil]
  end

  @type t :: %__MODULE__{
          id: String.t(),
          title: String.t(),
          date: String.t(),
          items: [Item.t()]
        }

  @enforce_keys [:id, :title, :date, :items]
  defstruct [:id, :title, :date, :items]

  @kinds %{"Feature" => :feature, "Improvement" => :improvement, "Fix" => :fix}
  @audiences %{"Streamer" => :streamer, "Viewer" => :viewer}
  @order %{feature: 0, improvement: 1, fix: 2}

  @bullet ~r/^\*\s+((?:\[\w+\])+)\s*\*\*(.+?)\*\*\s*[-—–]\s*(.+)$/

  @doc """
  Builds a changelog entry from its file path, attributes and raw markdown body.

  The entry ID is the file name without extension. Items are ordered features first, then improvements, then fixes.
  """
  @spec build(Path.t(), map(), String.t()) :: t()
  def build(filename, attrs, body) do
    id = filename |> Path.basename() |> Path.rootname()

    items =
      body
      |> bullets()
      |> Enum.map(&item!(&1, id, filename))
      |> Enum.sort_by(&@order[&1.kind])

    struct!(__MODULE__, [id: id, items: items] ++ Map.to_list(attrs))
  end

  # Groups lines into {bullet line, indented detail lines}.
  defp bullets(body) do
    body
    |> String.split("\n")
    |> Enum.reduce([], fn
      "*" <> _ = line, acc -> [{String.trim(line), []} | acc]
      line, [{bullet, details} | rest] -> [{bullet, [line | details]} | rest]
      line, [] -> if String.trim(line) == "", do: [], else: raise(ArgumentError, "text before the first bullet: #{line}")
    end)
    |> Enum.reverse()
    |> Enum.map(fn {bullet, details} -> {bullet, Enum.reverse(details)} end)
  end

  defp item!({line, details}, month, filename) do
    case Regex.run(@bullet, line, capture: :all_but_first) do
      [labels, title, text] ->
        {kinds, audiences} = labels!(labels, line, filename)

        %Item{
          id: month <> "-" <> slug(title),
          kind: kind!(kinds, line, filename),
          audiences: audiences!(audiences, line, filename),
          title: title,
          text: text,
          details: details(details)
        }

      nil ->
        invalid!(filename, line, "expected `* [Kind][Audience] **Title** - text`")
    end
  end

  defp slug(title) do
    title |> String.downcase() |> String.replace(~r/[^a-z0-9]+/, "-") |> String.trim("-")
  end

  defp details(lines) do
    case lines |> Enum.map_join("\n", &String.replace_prefix(&1, "  ", "")) |> String.trim() do
      "" -> nil
      markdown -> MDEx.to_html!(markdown, extension: [autolink: true], render: [unsafe: true])
    end
  end

  defp labels!(labels, line, filename) do
    ~r/\[(\w+)\]/
    |> Regex.scan(labels, capture: :all_but_first)
    |> List.flatten()
    |> Enum.reduce({[], []}, fn label, {kinds, audiences} ->
      cond do
        Map.has_key?(@kinds, label) -> {kinds ++ [@kinds[label]], audiences}
        Map.has_key?(@audiences, label) -> {kinds, audiences ++ [@audiences[label]]}
        true -> invalid!(filename, line, "unknown label [#{label}]")
      end
    end)
  end

  defp kind!([kind], _line, _filename), do: kind
  defp kind!(_, line, filename), do: invalid!(filename, line, "expected exactly one kind: [Feature], [Improvement] or [Fix]")

  defp audiences!([], line, filename), do: invalid!(filename, line, "expected at least one audience: [Streamer] or [Viewer]")
  defp audiences!(audiences, _line, _filename), do: Enum.uniq(audiences)

  defp invalid!(filename, line, reason) do
    raise ArgumentError, "invalid changelog bullet in #{filename}: #{reason}\n\n    #{line}"
  end
end

defmodule PremiereEcoute.Changelog.Markdown do
  @moduledoc """
  Keeps changelog bodies as raw markdown: `PremiereEcoute.Changelog.Entry` parses them into items.
  """

  @doc false
  @spec convert(Path.t(), String.t(), map(), keyword()) :: String.t()
  def convert(_path, body, _attrs, _opts), do: body
end

defmodule PremiereEcouteWeb.Static.Changelog do
  @moduledoc """
  Changelog publisher.

  Publishes changelog entries from markdown files using NimblePublisher, providing access to application version history and release notes.
  """

  use NimblePublisher,
    build: PremiereEcoute.Changelog.Entry,
    from: Application.app_dir(:premiere_ecoute, "priv/changelog/*.md"),
    as: :changelog,
    html_converter: PremiereEcoute.Changelog.Markdown

  alias PremiereEcoute.Changelog.Entry

  @doc """
  Returns all changelog entries.

  Retrieves the complete list of changelog entries parsed from markdown files at compile time.
  """
  @spec all_entries() :: [Entry.t()]
  def all_entries, do: Enum.sort_by(@changelog, & &1.id, :desc)

  @doc """
  Retrieves a specific changelog entry by its ID.

  Returns the changelog entry matching the given ID or nil if not found.
  """
  @spec get_entry(String.t()) :: Entry.t() | nil
  def get_entry(id), do: Enum.find(all_entries(), &(&1.id == id))
end
