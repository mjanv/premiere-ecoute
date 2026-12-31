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
    <.changelog_page flash={@flash} current_scope={@current_scope} title={gettext("What's new")}>
      <.month :for={entry <- @entries} entry={entry} />
    </.changelog_page>
    """
  end

  def render(%{live_action: :show} = assigns) do
    ~H"""
    <.changelog_page
      :for={entry <- @entries}
      flash={@flash}
      current_scope={@current_scope}
      title={entry.title}
      back={~p"/changelog"}
      back_label={gettext("All updates")}
    >
      <.month entry={entry} heading={false} />
    </.changelog_page>
    """
  end

  # Page shell: header, audience and kind filters, the month timeline in its inner block.
  attr :flash, :map, required: true
  attr :current_scope, :map, default: nil
  attr :title, :string, required: true
  attr :back, :string, default: nil
  attr :back_label, :string, default: nil
  slot :inner_block, required: true

  defp changelog_page(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="changelog-container">
        <.page_header title={@title} palette="sky">
          <:action :if={@back}><.button navigate={@back}>{@back_label}</.button></:action>
          <:action>
            <.button href="https://github.com/mjanv/premiere-ecoute/blob/main/CHANGELOG.md" target="_blank" rel="noopener noreferrer">
              GitHub
            </.button>
          </:action>
        </.page_header>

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
    </Layouts.app>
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
            <.board_tag :for={audience <- item.audiences} palette={audience_palette(audience)}>{audience_label(audience)}</.board_tag>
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
          <.board_tag :for={audience <- item.audiences} palette={audience_palette(audience)}>{audience_label(audience)}</.board_tag>
          <span class={"changelog-kind changelog-kind-#{item.kind}"}>{kind_label(item.kind)}</span>
        </div>
        <p class="changelog-modal-lead">{item.text}</p>
        <div class="changelog-details">{raw(item.details)}</div>
      </.modal>
    </section>
    """
  end

  defp audience_palette(:streamer), do: "lilac"
  defp audience_palette(:viewer), do: "rose"

  defp audience_label(:streamer), do: gettext("Streamer")
  defp audience_label(:viewer), do: gettext("Viewer")

  defp kind_label(:feature), do: gettext("Feature")
  defp kind_label(:improvement), do: gettext("Improvement")
  defp kind_label(:fix), do: gettext("Fix")
end
