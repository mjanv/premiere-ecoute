defmodule PremiereEcouteWeb.Layouts do
  @moduledoc """
  This module holds different layouts used by your application.

  See the `layouts` directory for all templates available.
  The "root" layout is a skeleton rendered as part of the
  application router. The "app" layout is rendered as component
  in regular views and live views.
  """

  use PremiereEcouteWeb, :html

  import PremiereEcouteWeb.Components.Header
  import PremiereEcouteWeb.Components.Menu

  embed_templates "*"

  @doc """
  Renders the app layout for our streaming dashboard

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  @spec app(map()) :: Phoenix.LiveView.Rendered.t()
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://hexdocs.pm/phoenix/scopes.html)"

  attr :current_page, :string, default: nil, doc: "current page identifier for highlighting active nav items"

  attr :show_modal, :boolean, default: false, doc: "whether a modal is currently open"

  attr :banners, :list, default: [], doc: "list of currently rate-limited API atoms"

  attr :header, :boolean, default: true, doc: "whether the header is shown"

  attr :tabs, :boolean, default: true, doc: "whether the tabs of the section of the page are shown"

  attr :footer_class, :string,
    default: nil,
    doc: "class of the footer, which can give it the colours of the page by setting the `--color-dark-*` variables it uses"

  slot :inner_block, required: true

  def app(assigns) do
    assigns = assign(assigns, :current_user, assigns.current_scope && Map.get(assigns.current_scope, :user))

    ~H"""
    <div class={[
      "min-h-screen bg-gray-900 flex flex-col",
      @header && "pixel-page",
      @current_user && "menu-page",
      @show_modal && "blur-sm"
    ]}>
      <.menu current_user={@current_user} current_page={@current_page} />
      <div class="flex flex-1">
        <!-- Header + banners + main content -->
        <div class="flex flex-col flex-1 min-w-0">
          <.app_header :if={@header} current_user={@current_user} current_scope={@current_scope} current_page={@current_page} menu />

          <!-- Spotify connection notification for streamers -->
          <%= if @current_user && @current_user.role in [:streamer, :admin] && needs_spotify_connection?(@current_user) do %>
            <div id="connect-spotify" class="bg-green-600 px-6 py-2">
              <div class="flex items-center justify-between">
                <div class="flex items-center space-x-3">
                  <svg class="w-5 h-5 text-white" fill="currentColor" viewBox="0 0 24 24">
                    <path d="M12 0C5.4 0 0 5.4 0 12s5.4 12 12 12 12-5.4 12-12S18.66 0 12 0zm5.521 17.34c-.24.359-.66.48-1.021.24-2.82-1.74-6.36-2.101-10.561-1.141-.418.122-.779-.179-.899-.539-.12-.421.18-.78.54-.9 4.56-1.021 8.52-.6 11.64 1.32.42.18.479.659.301 1.02zm1.44-3.3c-.301.42-.841.6-1.262.3-3.239-1.98-8.159-2.58-11.939-1.38-.479.12-1.02-.12-1.14-.6-.12-.48.12-1.021.6-1.141C9.6 9.9 15 10.561 18.72 12.84c.361.181.48.78.241 1.2zm.12-3.36C15.24 8.4 8.82 8.16 5.16 9.301c-.6.179-1.2-.181-1.38-.721-.18-.601.18-1.2.72-1.381 4.26-1.32 11.28-1.02 15.721 1.621.539.3.719 1.02.42 1.56-.299.421-1.02.599-1.559.3z" />
                  </svg>
                  <span class="text-white font-medium">
                    {gettext("Connect your Spotify account to manage music playback")}
                  </span>
                </div>
                <.link
                  href={~p"/auth/spotify"}
                  class="inline-flex items-center px-4 py-2 bg-white text-green-600 rounded-lg text-sm font-medium hover:bg-gray-100 transition-colors"
                >
                  {gettext("Connect Spotify")}
                </.link>
              </div>
            </div>
          <% end %>

          <!-- Rate limit banners for circuit-broken APIs -->
          <%= for {api, message, expires_at} <- @banners do %>
            <div class="bg-yellow-600 px-6 py-2">
              <div class="flex items-center space-x-3">
                <svg
                  class="w-5 h-5 text-white flex-shrink-0"
                  fill="none"
                  viewBox="0 0 24 24"
                  stroke="currentColor"
                  stroke-width="2"
                >
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    d="M12 9v2m0 4h.01M10.29 3.86L1.82 18a2 2 0 001.71 3h16.94a2 2 0 001.71-3L13.71 3.86a2 2 0 00-3.42 0z"
                  />
                </svg>
                <span class="text-white font-medium">
                  {gettext("%{api} API unavailable", api: api |> to_string() |> String.capitalize())}
                  {" — "}
                  <span class="font-normal">{message}</span>
                  <%= if expires_at do %>
                    {" — "}
                    {gettext("retrying at %{time}", time: Calendar.strftime(expires_at, "%H:%M:%S UTC"))}
                  <% end %>
                </span>
              </div>
            </div>
          <% end %>

          <.section_tabs :if={@tabs} current_user={@current_user} current_page={@current_page} />

          <!-- Main content area -->
          <main class="flex-1">
            {render_slot(@inner_block)}
          </main>
        </div>
      </div>

      <footer
        class={["app-footer py-4 px-6 mt-auto", @footer_class]}
        style={if(!@header, do: "border-top: 1px solid var(--color-dark-800); background-color: var(--color-dark-900);")}
      >
        <div class="max-w-5xl mx-auto text-center">
          <div class="flex flex-wrap justify-center items-center gap-x-3 gap-y-1">
            <span class="text-sm font-medium" style="color: var(--color-dark-300);">
              v{PremiereEcoute.version()}
            </span>
            <span class="text-sm" style="color: var(--color-dark-500);">&bull;</span>
            <.link
              href={~p"/changelog"}
              class="text-sm font-medium transition-colors hover:text-white"
              style="color: var(--color-dark-300);"
            >
              {gettext("Changelog")}
            </.link>
            <span class="text-sm" style="color: var(--color-dark-500);">&bull;</span>
            <.link
              href={~p"/legal/privacy"}
              class="text-sm font-medium transition-colors hover:text-white"
              style="color: var(--color-dark-300);"
            >
              {gettext("Privacy")}
            </.link>
            <span class="text-sm" style="color: var(--color-dark-500);">&bull;</span>
            <.link
              href={~p"/legal/cookies"}
              class="text-sm font-medium transition-colors hover:text-white"
              style="color: var(--color-dark-300);"
            >
              {gettext("Cookies")}
            </.link>
            <span class="text-sm" style="color: var(--color-dark-500);">&bull;</span>
            <.link
              href={~p"/legal/terms"}
              class="text-sm font-medium transition-colors hover:text-white"
              style="color: var(--color-dark-300);"
            >
              {gettext("Terms")}
            </.link>
            <span class="text-sm" style="color: var(--color-dark-500);">&bull;</span>
            <.link
              href={~p"/legal/contact"}
              class="text-sm font-medium transition-colors hover:text-white"
              style="color: var(--color-dark-300);"
            >
              {gettext("Contact")}
            </.link>
            <span class="text-sm" style="color: var(--color-dark-500);">&bull;</span>
            <.link
              href={~p"/api/swaggerui"}
              class="text-sm font-medium transition-colors hover:text-white"
              style="color: var(--color-dark-300);"
            >
              {gettext("API")}
            </.link>
            <span class="text-sm" style="color: var(--color-dark-500);">&bull;</span>
            <.link
              href={~p"/docs/mcp"}
              class="text-sm font-medium transition-colors hover:text-white"
              style="color: var(--color-dark-300);"
            >
              MCP
            </.link>
            <span class="text-sm" style="color: var(--color-dark-500);">&bull;</span>
            <.link
              href={~p"/sessions/feed.xml"}
              class="text-sm font-medium transition-colors hover:text-white"
              style="color: var(--color-dark-300);"
            >
              RSS
            </.link>
          </div>
        </div>
      </footer>
    </div>

    <.flash_group flash={@flash} />
    """
  end

  defp needs_spotify_connection?(user), do: user.spotify == nil

  @doc """
  Retrieves user's preferred theme from their profile settings.

  Returns "light", "dark", or nil (for system preference) based on user profile color scheme configuration with dark as fallback.
  """
  @spec get_user_theme(map()) :: String.t() | nil
  def get_user_theme(assigns) do
    with %{current_scope: scope} when not is_nil(scope) <- assigns,
         %{user: user} when not is_nil(user) <- scope,
         %{profile: profile} when not is_nil(profile) <- user,
         color_scheme when not is_nil(color_scheme) <- profile.color_scheme do
      case color_scheme do
        :light -> "light"
        :dark -> "dark"
        # Let browser handle system preference
        :system -> nil
        # Default fallback
        _ -> "dark"
      end
    else
      # Default fallback when any part of the chain is missing
      _ -> "dark"
    end
  end

  @doc """
  Retrieves user's sound effects preference from their profile settings.

  Returns "true" or "false" based on user profile configuration, defaulting to "true" when unset.
  """
  @spec get_sound_effects_enabled(map()) :: String.t()
  def get_sound_effects_enabled(assigns) do
    with %{current_scope: scope} when not is_nil(scope) <- assigns,
         %{user: user} when not is_nil(user) <- scope,
         %{profile: profile} when not is_nil(profile) <- user,
         enabled when is_boolean(enabled) <- profile.sound_effects_enabled do
      to_string(enabled)
    else
      _ -> "true"
    end
  end

  @doc """
  Returns the PostHog API key, or `nil` when analytics are disabled or not configured.
  """
  @spec posthog_api_key() :: String.t() | nil
  def posthog_api_key do
    if Application.get_env(:posthog, :enable, true), do: Application.get_env(:posthog, :api_key)
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  @spec flash_group(map()) :: Phoenix.LiveView.Rendered.t()
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />
      <.flash kind={:warning} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={show(".phx-client-error #client-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={show(".phx-server-error #server-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end
end
