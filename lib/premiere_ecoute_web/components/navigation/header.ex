defmodule PremiereEcouteWeb.Components.Header do
  @moduledoc """
  Provides header component for navigation and user menu.
  """

  use PremiereEcouteWeb, :html

  @doc """
  Renders the mark of the application: a record.

  Its grooves, the edge of its label and its spindle hole are cut out of it, so what is behind shows through.
  """
  @spec record(map()) :: Phoenix.LiveView.Rendered.t()
  attr(:id, :string, default: "logo", doc: "to set where a page has several of them, the cuts being referred to by id")
  attr(:class, :any, default: nil)

  def record(assigns) do
    ~H"""
    <svg class={@class} viewBox="0 0 24 24" aria-hidden="true">
      <mask id={"#{@id}-grooves"}>
        <circle cx="12" cy="12" r="12" fill="white" />
        <g fill="none" stroke="black">
          <circle cx="12" cy="12" r="9.6" stroke-width="0.5" />
          <circle cx="12" cy="12" r="7.6" stroke-width="0.5" />
          <circle cx="12" cy="12" r="5.6" stroke-width="1.1" />
        </g>
        <circle cx="12" cy="12" r="1.2" fill="black" />
      </mask>
      <circle cx="12" cy="12" r="12" fill="currentColor" mask={"url(##{@id}-grooves)"} />
    </svg>
    """
  end

  @doc """
  Renders the application header with navigation and user menu.
  """
  @spec app_header(map()) :: Phoenix.LiveView.Rendered.t()
  attr(:current_user, :any, default: nil, doc: "the current authenticated user")

  attr(:current_scope, :any,
    default: nil,
    doc: "the current user scope (including impersonation context)"
  )

  attr(:current_page, :string, default: nil, doc: "the current page identifier")

  attr(:menu, :boolean, default: false, doc: "whether the menu, which carries the mark on a large screen, is next to the header")

  def app_header(assigns) do
    ~H"""
    <!-- Impersonation banner - shown when admin is impersonating another user -->
    <%= if @current_scope && Map.get(@current_scope, :impersonating?, false) do %>
      <div class="bg-yellow-600 px-6 py-2">
        <div class="flex items-center justify-between">
          <div class="flex items-center space-x-3">
            <svg class="w-5 h-5 text-white" fill="currentColor" viewBox="0 0 20 20">
              <path d="M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z" />
            </svg>
            <span class="text-white font-medium">
              Admin Impersonation: Viewing as {@current_scope.user.username}
            </span>
          </div>
          <.link
            href={~p"/admin/impersonation"}
            method="delete"
            class="btn btn-outline btn-sm"
          >
            Switch Back to Admin
          </.link>
        </div>
      </div>
    <% end %>

    <header class="app-header">
      <.link
        href={~p"/"}
        class="flex items-center gap-[0.45em] text-lg sm:text-xl font-extrabold tracking-tight hover:opacity-80 transition-opacity"
      >
        <.record class={["w-[1.2em] h-[1.2em] shrink-0", @menu && @current_user && "md:hidden"]} />
        <span class="whitespace-nowrap max-[24rem]:sr-only">Premiere Ecoute</span>
      </.link>

      <div :if={@current_user} class="flex items-center">
        <.link
          :if={recap = wrapped_recap(@current_user)}
          id="wrapped-link"
          href={~p"/wrapped/#{recap.year}"}
          class="header-tool header-tool-labelled"
          aria-label={gettext("Wrapped %{year}", year: recap.year)}
        >
          <.icon name="hero-sparkles" class="w-5 h-5" />
          <span class="hidden lg:inline">{gettext("Wrapped %{year}", year: recap.year)}</span>
        </.link>
        <.link href={~p"/wantlist"} class="header-tool" title={gettext("My wantlist")}>
          <.pixel_icon name="heart" />
        </.link>
        <!-- Notification bell -->
        <.live_component
          module={PremiereEcouteWeb.Live.Components.NotificationsComponent}
          id="notifications"
          current_user={@current_user}
        />
        <PremiereEcouteWeb.Components.Navigation.KofiLink.kofi_link />
        <!-- User Menu Dropdown -->
        <div class="header-user" x-data="{ open: false }" @click.outside="open = false" @keydown.escape="open = false">
          <button
            type="button"
            @click="open = !open"
            class="header-tool"
            aria-label={gettext("Account")}
            aria-controls="user-menu"
            x-bind:aria-expanded="open"
          >
            <span class="header-face" aria-hidden="true">{@current_user.username |> String.first() |> String.upcase()}</span>
            <span class="header-name">{@current_user.username}</span>
          </button>

          <nav id="user-menu" class="header-menu pixel-lilac" aria-label={gettext("Account")} x-show="open" style="display: none;">
            <.menu_item icon="account" label={gettext("Account")} href={~p"/users/account"} />
            <.menu_item :if={@current_user.role == :admin} icon="admin" label={gettext("Admin")} href={~p"/admin"} />
            <.menu_item :if={@current_user.role == :admin} icon="jobs" label="Oban" href={~p"/oban"} />
            <.menu_item
              :if={Application.get_env(:premiere_ecoute, :environment) == :dev and @current_user.twitch}
              icon="chat"
              label="Fake Twitch Chat"
              href={"http://localhost:#{Application.get_env(:premiere_ecoute, :ports)[:mock]}/#{@current_user.twitch.user_id}/chat"}
              target="_blank"
            />
            <.menu_item icon="logout" label={gettext("Log Out")} href={~p"/users/log-out"} method="delete" />
          </nav>
        </div>
      </div>
    </header>
    """
  end

  attr :icon, :string, required: true
  attr :label, :string, required: true
  attr :class, :any, default: nil
  attr :rest, :global, include: ~w(href method target)

  defp menu_item(assigns) do
    ~H"""
    <.link class={["header-menu-item", @class]} {@rest}><.pixel_icon name={@icon} />{@label}</.link>
    """
  end

  # The Wrapped shown in the navbar: only for users the feature is enabled for, once their recap is ready.
  defp wrapped_recap(user) do
    if PremiereEcouteCore.FeatureFlag.enabled?(:wrapped, for: user),
      do: PremiereEcoute.Wrapped.available_recap(user)
  end
end
