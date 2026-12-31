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
  attr(:class, :string, default: nil)

  def record(assigns) do
    ~H"""
    <svg class={@class} viewBox="0 0 24 24" aria-hidden="true">
      <mask id="logo-grooves">
        <circle cx="12" cy="12" r="12" fill="white" />
        <g fill="none" stroke="black">
          <circle cx="12" cy="12" r="9.6" stroke-width="0.5" />
          <circle cx="12" cy="12" r="7.6" stroke-width="0.5" />
          <circle cx="12" cy="12" r="5.6" stroke-width="1.1" />
        </g>
        <circle cx="12" cy="12" r="1.2" fill="black" />
      </mask>
      <circle cx="12" cy="12" r="12" fill="currentColor" mask="url(#logo-grooves)" />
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
            class="bg-white text-yellow-600 px-4 py-2 rounded text-sm font-medium hover:bg-gray-100 transition-colors"
          >
            Switch Back to Admin
          </.link>
        </div>
      </div>
    <% end %>

    <header class="border-b px-6 py-4" style="background-color: var(--color-dark-900); border-color: var(--color-dark-800);">
      <div class="max-w-7xl mx-auto w-full flex items-center justify-between">
        <div class="flex items-center space-x-4">
          <.link href={~p"/"} class="flex items-center gap-[0.38em] text-2xl font-bold text-white hover:opacity-80 transition-opacity">
            <.record class="w-[1em] h-[1em] shrink-0" /> Premiere Ecoute
          </.link>
        </div>

        <div class="flex items-center space-x-4">
          <%= if @current_user do %>
            <!-- Authenticated user navigation -->
            <%= if recap = wrapped_recap(@current_user) do %>
              <.link
                id="wrapped-link"
                href={~p"/wrapped/#{recap.year}"}
                class="inline-flex items-center gap-1.5 rounded-full px-3 py-1 text-xs font-bold uppercase tracking-widest text-white shadow-lg shadow-pink-500/20 hover:opacity-90 transition-opacity"
                style="background: var(--gradient-primary);"
              >
                <.icon name="hero-sparkles" class="w-4 h-4" /> {gettext("Wrapped %{year}", year: recap.year)}
              </.link>
            <% end %>
            <%= if @current_user.role in [:streamer, :admin] and PremiereEcouteCore.FeatureFlag.enabled?(:radio, for: @current_user) do %>
              <.link
                href={~p"/radio/#{@current_user.username}"}
                class="text-xs font-bold uppercase tracking-widest text-gray-300 hover:text-white transition-colors mx-2"
              >
                {gettext("Radio")}
              </.link>
            <% end %>
            <%= if PremiereEcouteCore.FeatureFlag.enabled?(:billboards, for: @current_user) do %>
              <.link
                href={~p"/billboards"}
                class="text-xs font-bold uppercase tracking-widest text-gray-300 hover:text-white transition-colors mx-2"
              >
                {gettext("Billboards")}
              </.link>
            <% end %>
            <%= if PremiereEcouteCore.FeatureFlag.enabled?(:festivals, for: @current_user) do %>
              <.link
                href={~p"/festivals/new"}
                class="text-xs font-bold uppercase tracking-widest text-gray-300 hover:text-white transition-colors mx-2"
              >
                {gettext("Festivals")}
              </.link>
            <% end %>
            <%= if PremiereEcouteCore.FeatureFlag.enabled?(:users, for: @current_user) do %>
              <.link
                href={~p"/users"}
                class="text-xs font-bold uppercase tracking-widest text-gray-300 hover:text-white transition-colors mx-2"
              >
                {gettext("Members")}
              </.link>
            <% end %>
            <div class="w-px h-4 bg-gray-700 mx-2"></div>
            <PremiereEcouteWeb.Components.Navigation.KofiLink.kofi_link />
            <!-- Wantlist icon -->
            <.link
              href={~p"/wantlist"}
              class="text-gray-400 hover:text-white transition-colors"
              title={gettext("My wantlist")}
            >
              <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                <path
                  stroke-linecap="round"
                  stroke-linejoin="round"
                  stroke-width="2"
                  d="M4.318 6.318a4.5 4.5 0 000 6.364L12 20.364l7.682-7.682a4.5 4.5 0 00-6.364-6.364L12 7.636l-1.318-1.318a4.5 4.5 0 00-6.364 0z"
                />
              </svg>
            </.link>
            <!-- Notification bell -->
            <.live_component
              module={PremiereEcouteWeb.Live.Components.NotificationsComponent}
              id="notifications"
              current_user={@current_user}
            />
            <!-- User Menu Dropdown -->
            <div class="relative mx-2" x-data="{ open: false }">
              <button
                @click="open = !open"
                class="inline-flex items-center px-3 py-2 border rounded-lg text-sm font-medium text-gray-300 hover:text-white transition-colors"
                style="border-color: var(--color-dark-700); background-color: var(--color-dark-900);"
              >
                <svg class="w-4 h-4 mr-2" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    stroke-width="2"
                    d="M16 7a4 4 0 11-8 0 4 4 0 018 0zM12 14a7 7 0 00-7 7h14a7 7 0 00-7-7z"
                  />
                </svg>
                {@current_user.username}
                <svg class="w-4 h-4 ml-1" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                  <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 9l-7 7-7-7" />
                </svg>
              </button>

              <!-- Dropdown Menu -->
              <div
                x-show="open"
                @click.away="open = false"
                x-transition:enter="transition ease-out duration-100"
                x-transition:enter-start="transform opacity-0 scale-95"
                x-transition:enter-end="transform opacity-100 scale-100"
                x-transition:leave="transition ease-in duration-75"
                x-transition:leave-start="transform opacity-100 scale-100"
                x-transition:leave-end="transform opacity-0 scale-95"
                class="absolute right-0 mt-2 w-48 bg-gray-800 rounded-lg shadow-lg border border-gray-700 z-50"
                style="display: none;"
              >
                <div class="py-1">
                  <!-- Session management links moved to left sidebar, keeping only account-related items here -->

                  <!-- Admin (if admin user) -->
                  <%= if @current_user.role == :admin do %>
                    <!-- Divider -->
                    <div class="border-t border-gray-600 my-1"></div>
                    <.link
                      href={~p"/admin"}
                      class="flex items-center px-4 py-2 text-sm text-white hover:bg-gray-700 hover:text-gray-200 transition-colors"
                    >
                      <svg class="w-4 h-4 mr-3" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          stroke-width="2"
                          d="M9 12l2 2 4-4m5.618-4.016A11.955 11.955 0 0112 2.944a11.955 11.955 0 01-8.618 3.04A12.02 12.02 0 003 9c0 5.591 3.824 10.29 9 11.622 5.176-1.332 9-6.03 9-11.622 0-1.042-.133-2.052-.382-3.016z"
                        />
                      </svg>
                      {gettext("Admin")}
                    </.link>
                    <.link
                      href={~p"/oban"}
                      class="flex items-center px-4 py-2 text-sm text-white hover:bg-gray-700 hover:text-gray-200 transition-colors"
                    >
                      <svg class="w-4 h-4 mr-3" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          stroke-width="2"
                          d="M9 5H7a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2V7a2 2 0 00-2-2h-2M9 5a2 2 0 002 2h2a2 2 0 002-2M9 5a2 2 0 012-2h2a2 2 0 012 2m-3 7h3m-3 4h3m-6-4h.01M9 16h.01"
                        />
                      </svg>
                      {"Oban"}
                    </.link>
                  <% end %>

                  <!-- Dev mode fake Twitch link for testing -->
                  <%= if Application.get_env(:premiere_ecoute, :environment) == :dev and @current_user.twitch do %>
                    <!-- Divider -->
                    <div class="border-t border-gray-600 my-1"></div>
                    <a
                      href={"http://localhost:#{Application.get_env(:premiere_ecoute, :ports)[:mock]}/#{@current_user.twitch.user_id}/chat"}
                      target="_blank"
                      class="flex items-center px-4 py-2 text-sm text-purple-300 hover:bg-gray-700 hover:text-purple-200 transition-colors"
                    >
                      <svg class="w-4 h-4 mr-3" fill="currentColor" viewBox="0 0 24 24">
                        <path d="M11.571 4.714h1.715v5.143H11.57zm4.715 0H18v5.143h-1.714zM6 0L1.714 4.286v15.428h5.143V24l4.286-4.286h3.428L22.286 12V0zm14.571 11.143l-3.428 3.428h-3.429l-3 3v-3H6.857V1.714h13.714Z" />
                      </svg>
                      Fake Twitch Chat
                    </a>
                  <% end %>

                  <!-- Divider -->
                  <div class="border-t border-gray-600 my-1"></div>

                  <!-- Account -->
                  <.link
                    href={~p"/users/account"}
                    class="flex items-center px-4 py-2 text-sm text-gray-300 hover:bg-gray-700 hover:text-white transition-colors"
                  >
                    <svg class="w-4 h-4 mr-3" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                      <path
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        stroke-width="2"
                        d="M16 7a4 4 0 11-8 0 4 4 0 018 0zM12 14a7 7 0 00-7 7h14a7 7 0 00-7-7z"
                      />
                    </svg>
                    {gettext("Account")}
                  </.link>

                  <!-- Log Out -->
                  <.link
                    href={~p"/users/log-out"}
                    method="delete"
                    class="flex items-center px-4 py-2 text-sm text-red-300 hover:bg-gray-700 hover:text-red-200 transition-colors"
                  >
                    <svg class="w-4 h-4 mr-3" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                      <path
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        stroke-width="2"
                        d="M17 16l4-4m0 0l-4-4m4 4H7m6 4v1a3 3 0 01-3 3H6a3 3 0 01-3-3V7a3 3 0 013-3h4a3 3 0 013 3v1"
                      />
                    </svg>
                    {gettext("Log Out")}
                  </.link>
                </div>
              </div>
            </div>
          <% else %>
          <% end %>
        </div>
      </div>
    </header>
    """
  end

  # The Wrapped shown in the navbar: only for users the feature is enabled for, once their recap is ready.
  defp wrapped_recap(user) do
    if PremiereEcouteCore.FeatureFlag.enabled?(:wrapped, for: user),
      do: PremiereEcoute.Wrapped.available_recap(user)
  end
end
