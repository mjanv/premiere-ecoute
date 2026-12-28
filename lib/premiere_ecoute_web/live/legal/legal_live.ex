defmodule PremiereEcouteWeb.Legal.LegalLive do
  @moduledoc """
  Legal pages: privacy, cookies, terms, contact and podcast policy, one per live action.

  Documents come from `priv/legal/*.md`, compiled by `PremiereEcouteWeb.Static.Legal`. They are shown in French
  to French speakers and in English to everyone else, unless `?lang=` asks for one of the two.
  """

  use PremiereEcouteWeb, :live_view

  alias PremiereEcouteWeb.Static.Legal

  @french_months ~w(janvier février mars avril mai juin juillet août septembre octobre novembre décembre)

  # Below this number of sections, a table of contents takes more room than it saves
  @min_toc 4

  @impl true
  def mount(_params, _session, socket), do: {:ok, socket}

  @impl true
  def handle_params(params, _url, %{assigns: %{live_action: id}} = socket) do
    document = Legal.document(id, language(params))

    socket
    |> assign(page_title: document.title, document: document, toc?: length(document.toc) >= @min_toc)
    |> assign(:translated?, Legal.document(id, "en").language == "en")
    |> then(fn socket -> {:noreply, socket} end)
  end

  defp language(%{"lang" => language}) when language in ["fr", "en"], do: language
  defp language(_params), do: if(Gettext.get_locale(PremiereEcoute.Gettext) == "fr", do: "fr", else: "en")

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
                <p :if={@translated?} class="legal-language">
                  <%= if @document.language == "fr" do %>
                    <.link patch="?lang=en" lang="en">Read in English</.link>
                  <% else %>
                    This is a translation: the French version prevails. <.link patch="?lang=fr" lang="fr">Lire en français</.link>
                  <% end %>
                </p>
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
