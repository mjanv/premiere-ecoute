defmodule PremiereEcouteWeb.Components.Menu do
  @moduledoc """
  Main navigation of the authenticated users: a labelled rail on the left of the page, or a bar at the bottom of a
  phone. The pages of a section that holds several open next to the rail, and are tabs on a phone.

  They are all drawn from `sections/1`, so that a page is declared once.
  """

  use PremiereEcouteWeb, :html

  alias PremiereEcoute.Accounts.User
  alias PremiereEcouteCore.FeatureFlag

  @type tab :: %{label: String.t(), href: String.t(), pages: [String.t()]}
  @type section :: %{icon: String.t(), label: String.t(), tabs: [tab()]}

  # What fits on a phone next to "More"
  @bar 4

  @doc """
  Returns the sections a user can open: what they do on the application, then what they can explore.

  A section opens on its first tab. It is active on the `pages` of all its tabs, which are the `current_page` of `Layouts.app/1`.
  """
  @spec sections(User.t()) :: {[section()], [section()]}
  def sections(%User{} = user) do
    enabled? = &FeatureFlag.enabled?(&1, for: user)
    main = if user.role in [:streamer, :admin], do: streamer_sections(user, enabled?), else: viewer_sections(enabled?)

    {sections_with_tabs([section("home", gettext("Home"), [{gettext("Home"), ~p"/home", ["home"]}]) | main]),
     sections_with_tabs(explore_sections(user, enabled?))}
  end

  defp streamer_sections(user, enabled?) do
    [
      section("sessions", gettext("Sessions"), [
        enabled?.(:listening_sessions) && {gettext("All sessions"), ~p"/sessions", ["my_sessions"]},
        enabled?.(:listening_sessions) && enabled?.(:backlog) &&
          {gettext("Planning"), ~p"/sessions/backlog/planning", ["planning"]},
        enabled?.(:listening_sessions) && enabled?.(:backlog) && {gettext("Backlog"), ~p"/sessions/backlog", ["backlog"]},
        enabled?.(:listening_sessions) && {gettext("Retrospective"), ~p"/sessions/retrospective", ["retrospective"]},
        enabled?.(:listening_sessions) && {gettext("My votes"), ~p"/sessions/retrospective/votes", ["votes"]},
        enabled?.(:listening_sessions) && {gettext("Top charts"), ~p"/sessions/retrospective/tops", ["tops"]}
      ]),
      section("playlists", gettext("Playlists"), [
        enabled?.(:playlists) && {gettext("Library"), ~p"/playlists", ~w(library playlists_workflows automations)}
      ]),
      section("radio", gettext("Radio"), [
        enabled?.(:radio) && {gettext("Radio"), ~p"/radio/#{user.username}", ["radio"]}
      ]),
      section("collections", gettext("Collections"), [
        enabled?.(:collections) && {gettext("Collections"), ~p"/collections", ["collections"]}
      ]),
      section("podcasts", gettext("Podcasts"), [{gettext("Podcasts"), ~p"/studio/podcasts", ["podcasts"]}])
    ]
  end

  defp viewer_sections(enabled?) do
    [
      section("votes", gettext("My votes"), [
        enabled?.(:listening_sessions) &&
          {gettext("My votes"), ~p"/sessions/retrospective/votes", ~w(votes retrospective)}
      ]),
      section("tops", gettext("Top charts"), [
        enabled?.(:listening_sessions) && {gettext("Top charts"), ~p"/sessions/retrospective/tops", ["tops"]}
      ])
    ]
  end

  # The pages of the billboards and festivals are those of a streamer: a viewer only has their submissions
  defp explore_sections(user, enabled?) do
    streamer? = user.role in [:streamer, :admin]
    billboards = if streamer?, do: ~p"/billboards", else: ~p"/billboards/submissions"

    [
      section("agenda", gettext("Agenda"), [enabled?.(:agenda) && {gettext("Agenda"), ~p"/agenda", ["agenda"]}]),
      section("discography", gettext("Discography"), [
        enabled?.(:discography) && {gettext("Overview"), ~p"/discography", ["discography"]},
        enabled?.(:discography) && {gettext("Albums"), ~p"/discography/albums", ["albums"]},
        enabled?.(:discography) && {gettext("Artists"), ~p"/discography/artists", ["artists"]},
        enabled?.(:discography) && {gettext("Singles"), ~p"/discography/singles", ["singles"]}
      ]),
      section("billboards", gettext("Billboards"), [
        enabled?.(:billboards) && {gettext("Billboards"), billboards, ~w(billboards submissions)}
      ]),
      section("festivals", gettext("Festivals"), [
        streamer? && enabled?.(:festivals) && {gettext("Festivals"), ~p"/festivals/new", ["festivals"]}
      ]),
      section("community", gettext("Community"), [
        enabled?.(:users) && {gettext("Community"), ~p"/users", ["users"]}
      ])
    ]
  end

  defp section(icon, label, tabs) do
    %{icon: icon, label: label, tabs: for({label, href, pages} <- tabs, do: %{label: label, href: href, pages: pages})}
  end

  defp sections_with_tabs(sections), do: Enum.reject(sections, &(&1.tabs == []))

  defp active?(%{tabs: tabs}, page), do: Enum.any?(tabs, &active?(&1, page))
  defp active?(%{pages: pages}, page), do: page in pages

  @doc """
  Renders the navigation: the rail of a large screen and the bar of a phone. Renders nothing without a user.
  """
  @spec menu(map()) :: Phoenix.LiveView.Rendered.t()
  attr :current_user, :any, default: nil, doc: "the current authenticated user"
  attr :current_page, :string, default: nil, doc: "current page identifier for highlighting the active section"

  def menu(%{current_user: nil} = assigns), do: ~H""

  def menu(assigns) do
    {main, explore} = sections(assigns.current_user)
    {bar, more} = Enum.split(main, @bar)
    assigns = assign(assigns, main: main, explore: explore, bar: bar, more: more ++ explore)

    ~H"""
    <nav id="menu-rail" class="menu-rail" aria-label={gettext("Main menu")}>
      <.link href={~p"/home"} class="menu-mark" aria-label="Premiere Ecoute">
        <PremiereEcouteWeb.Components.Header.record id="menu-logo" class="w-7 h-7" />
      </.link>
      <.rail_section :for={section <- @main} section={section} page={@current_page} />
      <div :if={@explore != []} class="menu-rule" role="separator"></div>
      <.rail_section :for={section <- @explore} section={section} page={@current_page} />
    </nav>

    <nav id="menu-bar" class="menu-bar" aria-label={gettext("Main menu")} x-data="{ open: false }" @click.outside="open = false">
      <.menu_link :for={section <- @bar} section={section} page={@current_page} />
      <button
        :if={@more != []}
        type="button"
        class="menu-link"
        aria-controls="menu-more"
        x-bind:aria-expanded="open"
        x-bind:class={"open || #{Enum.any?(@more, &active?(&1, @current_page))} ? 'menu-link-active' : ''"}
        @click="open = !open"
      >
        <.pixel_icon name="more" />
        <span>{gettext("More")}</span>
      </button>
      <div id="menu-more" class="menu-more" x-show="open" style="display: none;">
        <.menu_link :for={section <- @more} section={section} page={@current_page} />
      </div>
    </nav>
    """
  end

  attr :section, :map, required: true
  attr :page, :string, default: nil

  # A section of the rail. The behaviour of its menu is in assets/js/rail_menu.js
  defp rail_section(%{section: %{tabs: [_, _ | _]}} = assigns) do
    ~H"""
    <div
      class="menu-section"
      x-data="railMenu"
      @pointerenter="enter"
      @pointerleave="leave"
      @focusout="blur"
      @keydown.escape="escape"
      @click.outside="open = false"
    >
      <.menu_link
        section={@section}
        page={@page}
        x-ref="link"
        x-bind:aria-expanded="open"
        aria-controls={"menu-#{@section.icon}"}
        @pointerdown="press"
        @click="toggle"
      />
      <div id={"menu-#{@section.icon}"} class="header-menu menu-pages pixel-lilac" x-ref="pages" x-show="open" style="display: none;">
        <.link :for={tab <- @section.tabs} href={tab.href} class="header-menu-item" aria-current={active?(tab, @page) && "page"}>
          {tab.label}
        </.link>
      </div>
    </div>
    """
  end

  defp rail_section(assigns), do: ~H"<.menu_link section={@section} page={@page} />"

  attr :section, :map, required: true
  attr :page, :string, default: nil
  attr :rest, :global, include: ~w(x-ref x-bind:aria-expanded @pointerdown @click)

  defp menu_link(assigns) do
    assigns = assign(assigns, :active, active?(assigns.section, assigns.page))

    ~H"""
    <.link
      href={hd(@section.tabs).href}
      class={["menu-link", @active && "menu-link-active"]}
      aria-current={@active && "page"}
      {@rest}
    >
      <.pixel_icon name={@section.icon} />
      <span>{@section.label}</span>
    </.link>
    """
  end

  @doc """
  Renders the tabs of the section of the current page, for a phone. Renders nothing for a section of a single page.
  """
  @spec section_tabs(map()) :: Phoenix.LiveView.Rendered.t()
  attr :current_user, :any, default: nil
  attr :current_page, :string, default: nil

  def section_tabs(assigns) do
    assigns = assign(assigns, :tabs, tabs(assigns.current_user, assigns.current_page))

    ~H"""
    <nav :if={match?([_, _ | _], @tabs)} id="section-tabs" class="section-tabs" aria-label={gettext("Section")}>
      <.link
        :for={tab <- @tabs}
        href={tab.href}
        class={["section-tab", active?(tab, @current_page) && "section-tab-active"]}
        aria-current={active?(tab, @current_page) && "page"}
      >
        {tab.label}
      </.link>
    </nav>
    """
  end

  defp tabs(nil, _page), do: []

  defp tabs(user, page) do
    {main, explore} = sections(user)
    Enum.find_value(main ++ explore, [], fn section -> active?(section, page) && section.tabs end)
  end
end
