defmodule PremiereEcouteWeb.Legal.LegalLive do
  @moduledoc """
  Legal pages: privacy, cookies, terms, contact and podcast policy, one per live action.

  Documents come from `priv/legal/*.md`, compiled by `PremiereEcouteWeb.Static.Legal`.
  """

  use PremiereEcouteWeb, :live_view

  alias PremiereEcouteWeb.Static.Legal

  @french_months ~w(janvier février mars avril mai juin juillet août septembre octobre novembre décembre)

  # Below this number of sections, a table of contents takes more room than it saves
  @min_toc 4

  @impl true
  def mount(_params, _session, socket) do
    document = Legal.document(socket.assigns.live_action)

    socket
    |> assign(page_title: document.title, document: document, toc?: length(document.toc) >= @min_toc)
    |> then(fn socket -> {:ok, socket} end)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} banners={assigns[:banners] || []} current_scope={assigns[:current_scope]}>
      <div class="legal-page">
        <div class="legal-container">
          <nav class="legal-tabs" aria-label={gettext("Legal pages")}>
            <.link
              :for={{action, path, label} <- pages()}
              navigate={path}
              class="legal-tab"
              aria-current={action == @live_action && "page"}
            >
              {label}
            </.link>
          </nav>

          <div class={["legal-layout", @toc? && "legal-layout-toc"]}>
            <nav :if={@toc?} class="legal-toc" aria-label={gettext("Contents")}>
              <.toc document={@document} />
            </nav>

            <article lang={@document.language} class="legal-document">
              <header>
                <h1>{@document.title}</h1>
                <p class="legal-date">{updated_on(@document)} · Version {@document.version}</p>
              </header>

              <details :if={@toc?} class="legal-toc-mobile">
                <summary>{gettext("Contents")}</summary>
                <.toc document={@document} />
              </details>

              {raw(@document.body)}
            </article>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  attr :document, :map, required: true

  defp toc(assigns) do
    ~H"""
    <ul lang={@document.language}>
      <li :for={{id, title} <- @document.toc}><a href={"##{id}"}>{title}</a></li>
    </ul>
    """
  end

  defp pages do
    [
      {:privacy, ~p"/legal/privacy", gettext("Privacy")},
      {:cookies, ~p"/legal/cookies", gettext("Cookies")},
      {:terms, ~p"/legal/terms", gettext("Terms")},
      {:contact, ~p"/legal/contact", gettext("Contact")}
    ]
  end

  # In the language of the document, which is not always the one of the interface
  defp updated_on(%{language: "fr", date: date}) do
    date = Date.from_iso8601!(date)
    day = if date.day == 1, do: "1er", else: date.day
    "Mis à jour le #{day} #{Enum.at(@french_months, date.month - 1)} #{date.year}"
  end

  defp updated_on(%{date: date}), do: "Updated on " <> (date |> Date.from_iso8601!() |> Calendar.strftime("%-d %B %Y"))
end
