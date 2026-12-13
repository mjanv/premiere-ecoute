defmodule PremiereEcouteWeb.Changelog.ChangelogLive do
  @moduledoc """
  Public changelog: every month of user-facing changes (`:index`) or a single month (`:show`).

  Entries come from `priv/changelog/*.md`, compiled by `PremiereEcouteWeb.Static.Changelog`.
  Audience and kind filters are pure CSS; items with details open them in a JS-state modal.
  """

  use PremiereEcouteWeb, :live_view

  alias PremiereEcouteWeb.Static.Changelog

  @impl true
  def mount(_params, _session, socket), do: {:ok, socket}

  @impl true
  def handle_params(_params, _url, %{assigns: %{live_action: :index}} = socket) do
    {:noreply, assign(socket, page_title: gettext("What's new"), entries: Changelog.all_entries())}
  end

  def handle_params(%{"id" => id}, _url, %{assigns: %{live_action: :show}} = socket) do
    case Changelog.get_entry(id) do
      nil -> {:noreply, push_navigate(socket, to: ~p"/changelog")}
      entry -> {:noreply, assign(socket, page_title: entry.title, entries: [entry])}
    end
  end

  @impl true
  def render(%{live_action: :index} = assigns) do
    ~H"""
    <.changelog_page title={gettext("What's new")} back="/" back_label={gettext("Home")}>
      <.month :for={entry <- @entries} entry={entry} />
    </.changelog_page>
    """
  end

  def render(%{live_action: :show} = assigns) do
    ~H"""
    <.changelog_page :for={entry <- @entries} title={entry.title} back={~p"/changelog"} back_label={gettext("All updates")}>
      <.month entry={entry} heading={false} />
    </.changelog_page>
    """
  end

  # Page shell: header, audience and kind filters, the month timeline in its inner block.
  attr :title, :string, required: true
  attr :back, :string, required: true
  attr :back_label, :string, required: true
  slot :inner_block, required: true

  defp changelog_page(assigns) do
    ~H"""
    <div class="changelog-page">
      <div class="changelog-container">
        <.link href={@back} class="changelog-back">
          <.icon name="hero-arrow-left" class="w-4 h-4" />
          {@back_label}
        </.link>

        <header class="changelog-header">
          <h1 class="changelog-heading">{@title}</h1>
          <a
            href="https://github.com/mjanv/premiere-ecoute/blob/main/CHANGELOG.md"
            target="_blank"
            rel="noopener noreferrer"
            class="changelog-source"
          >
            <svg viewBox="0 0 16 16" class="w-4 h-4" fill="currentColor" aria-hidden="true">
              <path d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27.68 0 1.36.09 2 .27 1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.013 8.013 0 0016 8c0-4.42-3.58-8-8-8z" />
            </svg>
            GitHub
          </a>
        </header>

        <input type="radio" name="changelog-audience" id="changelog-filter-all" class="changelog-filter-input" checked />
        <input type="radio" name="changelog-audience" id="changelog-filter-streamer" class="changelog-filter-input" />
        <input type="radio" name="changelog-audience" id="changelog-filter-viewer" class="changelog-filter-input" />
        <input type="radio" name="changelog-kind" id="changelog-kind-all" class="changelog-filter-input" checked />
        <input type="radio" name="changelog-kind" id="changelog-kind-feature" class="changelog-filter-input" />
        <input type="radio" name="changelog-kind" id="changelog-kind-improvement" class="changelog-filter-input" />
        <input type="radio" name="changelog-kind" id="changelog-kind-fix" class="changelog-filter-input" />

        <div class="changelog-toolbar">
          <nav class="changelog-filters" aria-label={gettext("Filter by audience")}>
            <label for="changelog-filter-all" class="changelog-filter" data-filter="all">{gettext("Everyone")}</label>
            <label for="changelog-filter-streamer" class="changelog-filter" data-filter="streamer">
              <.icon name="hero-video-camera" class="w-4 h-4" />{gettext("Streamers")}
            </label>
            <label for="changelog-filter-viewer" class="changelog-filter" data-filter="viewer">
              <.icon name="hero-chat-bubble-left-right" class="w-4 h-4" />{gettext("Viewers")}
            </label>
          </nav>

          <nav class="changelog-filters" aria-label={gettext("Filter by kind of change")}>
            <label for="changelog-kind-all" class="changelog-filter" data-kind-filter="all">{gettext("All")}</label>
            <label for="changelog-kind-feature" class="changelog-filter" data-kind-filter="feature">
              <span class="changelog-kind changelog-kind-feature"></span>{gettext("Features")}
            </label>
            <label for="changelog-kind-improvement" class="changelog-filter" data-kind-filter="improvement">
              <span class="changelog-kind changelog-kind-improvement"></span>{gettext("Improvements")}
            </label>
            <label for="changelog-kind-fix" class="changelog-filter" data-kind-filter="fix">
              <span class="changelog-kind changelog-kind-fix"></span>{gettext("Fixes")}
            </label>
          </nav>
        </div>

        <div class="changelog-timeline">
          {render_slot(@inner_block)}
        </div>

        <p class="changelog-empty">{gettext("Nothing here yet for this selection.")}</p>
      </div>
    </div>
    """
  end

  # One month of the timeline. Items with details open them in a modal.
  attr :entry, :map, required: true
  attr :heading, :boolean, default: true, doc: "show the month title, linking to its own page"

  defp month(assigns) do
    ~H"""
    <section class="changelog-month">
      <span class="changelog-dot" aria-hidden="true"></span>
      <h2 :if={@heading} class="changelog-month-title">
        <.link navigate={~p"/changelog/#{@entry.id}"}>{@entry.title}</.link>
      </h2>
      <ul class="changelog-month-body">
        <li
          :for={item <- @entry.items}
          class="changelog-item"
          data-audience={Enum.join(item.audiences, " ")}
          data-kind={item.kind}
        >
          <div class="changelog-badges">
            <span :for={audience <- item.audiences} class={"changelog-badge changelog-badge-#{audience}"}>
              {audience_label(audience)}
            </span>
            <span class={"changelog-kind changelog-kind-#{item.kind}"}>{kind_label(item.kind)}</span>
          </div>
          <h3 class="changelog-item-title">{item.title}</h3>
          <p class="changelog-item-text">{item.text}</p>
          <button
            :if={item.details}
            id={"change-#{item.id}-open"}
            type="button"
            class="changelog-item-open"
            phx-click={show_modal("change-#{item.id}")}
          >
            {gettext("Read more")} <.icon name="hero-arrow-right" class="w-3.5 h-3.5" />
          </button>
        </li>
      </ul>

      <.modal :for={item <- @entry.items} :if={item.details} id={"change-#{item.id}"} size="lg" class="changelog-modal">
        <:header>{item.title}</:header>
        <div class="changelog-badges">
          <span :for={audience <- item.audiences} class={"changelog-badge changelog-badge-#{audience}"}>
            {audience_label(audience)}
          </span>
          <span class={"changelog-kind changelog-kind-#{item.kind}"}>{kind_label(item.kind)}</span>
        </div>
        <p class="changelog-modal-lead">{item.text}</p>
        <div class="changelog-details">{raw(item.details)}</div>
      </.modal>
    </section>
    """
  end

  defp audience_label(:streamer), do: gettext("Streamer")
  defp audience_label(:viewer), do: gettext("Viewer")

  defp kind_label(:feature), do: gettext("Feature")
  defp kind_label(:improvement), do: gettext("Improvement")
  defp kind_label(:fix), do: gettext("Fix")
end
