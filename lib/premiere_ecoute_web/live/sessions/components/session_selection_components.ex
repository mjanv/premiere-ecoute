defmodule PremiereEcouteWeb.Sessions.Components.SessionSelectionComponents do
  @moduledoc """
  Components for the session selection/creation flow.

  Provides step-by-step UI components for configuring a new listening session:
  source buttons, content selection (album/playlist/track/free), vote options,
  and the random album pick modal.
  """

  use PremiereEcouteWeb, :html

  alias PremiereEcouteWeb.Components.AlbumTrackDisplay

  # ---------------------------------------------------------------------------
  # Step 1: Source selection buttons
  # ---------------------------------------------------------------------------

  @doc "Renders the four source selection buttons with feature-flag-based disabling."
  attr :source_type, :string, default: nil
  attr :current_scope, :map, required: true

  @spec source_buttons(map()) :: Phoenix.LiveView.Rendered.t()
  def source_buttons(assigns) do
    ~H"""
    <% album_enabled = PremiereEcouteCore.FeatureFlag.enabled?(:listening_session_album, for: @current_scope.user)
    playlist_enabled = PremiereEcouteCore.FeatureFlag.enabled?(:listening_session_playlist, for: @current_scope.user)
    single_enabled = PremiereEcouteCore.FeatureFlag.enabled?(:listening_session_single, for: @current_scope.user)
    free_enabled = PremiereEcouteCore.FeatureFlag.enabled?(:listening_session_free, for: @current_scope.user)
    clip_enabled = PremiereEcouteCore.FeatureFlag.enabled?(:listening_session_clip, for: @current_scope.user) %>
    <div class="grid grid-cols-5 gap-4 max-w-2xl ml-16">
      <button
        class={[
          "p-4 rounded-lg border-2 transition-all text-left",
          if !album_enabled do
            "border-gray-700 bg-gray-900/30 text-gray-600 cursor-not-allowed opacity-50"
          else
            if @source_type == "album",
              do: "border-purple-500 bg-purple-500/10 text-white",
              else: "border-gray-600 bg-gray-800/50 text-gray-300 hover:border-gray-500 hover:bg-gray-800"
          end
        ]}
        phx-click={if album_enabled, do: "select_source"}
        phx-value-source="album"
        disabled={!album_enabled}
      >
        <div class="flex items-center space-x-3">
          <svg class="w-6 h-6" fill="currentColor" viewBox="0 0 20 20">
            <path
              fill-rule="evenodd"
              d="M10 18a8 8 0 100-16 8 8 0 000 16zm0-2a6 6 0 100-12 6 6 0 000 12zm0-3a3 3 0 100-6 3 3 0 000 6zm0-1.5a1.5 1.5 0 100-3 1.5 1.5 0 000 3z"
              clip-rule="evenodd"
            />
          </svg>
          <div>
            <h3 class="font-semibold">{gettext("Album")}</h3>
            <p class="text-sm opacity-70">{gettext("From Spotify")}</p>
          </div>
        </div>
      </button>

      <button
        class={[
          "p-4 rounded-lg border-2 transition-all text-left",
          if !playlist_enabled do
            "border-gray-700 bg-gray-900/30 text-gray-600 cursor-not-allowed opacity-50"
          else
            if @source_type == "playlist",
              do: "border-emerald-500 bg-emerald-500/10 text-white",
              else: "border-gray-600 bg-gray-800/50 text-gray-300 hover:border-gray-500 hover:bg-gray-800"
          end
        ]}
        phx-click={if playlist_enabled, do: "select_source"}
        phx-value-source="playlist"
        disabled={!playlist_enabled}
      >
        <div class="flex items-center space-x-3">
          <svg class="w-6 h-6" fill="currentColor" viewBox="0 0 20 20">
            <path d="M3 4a1 1 0 000 2h14a1 1 0 000-2H3zm0 4a1 1 0 000 2h10a1 1 0 000-2H3zm0 4a1 1 0 000 2h6a1 1 0 000-2H3zm11 1a1 1 0 011-1h1v-1a1 1 0 012 0v1h1a1 1 0 010 2h-1v1a1 1 0 01-2 0v-1h-1a1 1 0 01-1-1z" />
          </svg>
          <div>
            <h3 class="font-semibold">{gettext("Playlist")}</h3>
            <p class="text-sm opacity-70">{gettext("From Spotify")}</p>
          </div>
        </div>
      </button>

      <button
        class={[
          "p-4 rounded-lg border-2 transition-all text-left",
          if !single_enabled do
            "border-gray-700 bg-gray-900/30 text-gray-600 cursor-not-allowed opacity-50"
          else
            if @source_type == "track",
              do: "border-cyan-500 bg-cyan-500/10 text-white",
              else: "border-gray-600 bg-gray-800/50 text-gray-300 hover:border-gray-500 hover:bg-gray-800"
          end
        ]}
        phx-click={if single_enabled, do: "select_source"}
        phx-value-source="track"
        disabled={!single_enabled}
      >
        <div class="flex items-center space-x-3">
          <svg class="w-6 h-6" fill="currentColor" viewBox="0 0 20 20">
            <path
              fill-rule="evenodd"
              d="M10 18a8 8 0 100-16 8 8 0 000 16zM9.555 7.168A1 1 0 008 8v4a1 1 0 001.555.832l3-2a1 1 0 000-1.664l-3-2z"
              clip-rule="evenodd"
            />
          </svg>
          <div>
            <h3 class="font-semibold">{gettext("Track")}</h3>
            <p class="text-sm opacity-70">{gettext("From Spotify")}</p>
          </div>
        </div>
      </button>

      <button
        class={[
          "p-4 rounded-lg border-2 transition-all text-left",
          if !free_enabled do
            "border-gray-700 bg-gray-900/30 text-gray-600 cursor-not-allowed opacity-50"
          else
            if @source_type == "free",
              do: "border-amber-500 bg-amber-500/10 text-white",
              else: "border-gray-600 bg-gray-800/50 text-gray-300 hover:border-gray-500 hover:bg-gray-800"
          end
        ]}
        phx-click={if free_enabled, do: "select_source"}
        phx-value-source="free"
        disabled={!free_enabled}
      >
        <div class="flex items-center space-x-3">
          <svg class="w-6 h-6" fill="currentColor" viewBox="0 0 20 20">
            <path
              fill-rule="evenodd"
              d="M11.3 1.046A1 1 0 0112 2v5h4a1 1 0 01.82 1.573l-7 10A1 1 0 018 18v-5H4a1 1 0 01-.82-1.573l7-10a1 1 0 011.12-.38z"
              clip-rule="evenodd"
            />
          </svg>
          <div>
            <h3 class="font-semibold">{gettext("Free")}</h3>
            <p class="text-sm opacity-70">{gettext("From Spotify")}</p>
          </div>
        </div>
      </button>

      <button
        class={[
          "p-4 rounded-lg border-2 transition-all text-left",
          if !clip_enabled do
            "border-gray-700 bg-gray-900/30 text-gray-600 cursor-not-allowed opacity-50"
          else
            if @source_type == "clip",
              do: "border-red-500 bg-red-500/10 text-white",
              else: "border-gray-600 bg-gray-800/50 text-gray-300 hover:border-gray-500 hover:bg-gray-800"
          end
        ]}
        phx-click={if clip_enabled, do: "select_source"}
        phx-value-source="clip"
        disabled={!clip_enabled}
      >
        <div class="flex items-center space-x-3">
          <svg class="w-6 h-6" fill="currentColor" viewBox="0 0 20 20">
            <path d="M2 6a2 2 0 012-2h8a2 2 0 012 2v8a2 2 0 01-2 2H4a2 2 0 01-2-2V6zm14.553 1.106A1 1 0 0016 8v4a1 1 0 00.553.894l2 1A1 1 0 0020 13V7a1 1 0 00-1.447-.894l-2 1z" />
          </svg>
          <div>
            <h3 class="font-semibold">{gettext("Clip")}</h3>
            <p class="text-sm opacity-70">{gettext("From YouTube")}</p>
          </div>
        </div>
      </button>
    </div>
    """
  end

  # ---------------------------------------------------------------------------
  # Step 2A: Album selection
  # ---------------------------------------------------------------------------

  @doc "Renders the album search input, results dropdown, and selected album info card."
  attr :selected_album, :any, required: true
  attr :search_albums, :any, required: true
  attr :search_form, :any, required: true
  attr :interlude_skip, :boolean, default: false
  attr :interlude_threshold_s, :integer, default: 45

  @spec album_step(map()) :: Phoenix.LiveView.Rendered.t()
  def album_step(assigns) do
    ~H"""
    <div class="mb-8 relative" id="step-2">
      <div class="flex items-center mb-6">
        <div
          id="step-circle-2"
          class="w-12 h-12 rounded-full text-white flex items-center justify-center text-lg font-bold mr-4 relative z-10 shadow-xl transition-all duration-500 bg-gray-600 ring-4 ring-gray-500/20"
        >
          2
        </div>
        <h2 class="text-2xl font-semibold text-white">{gettext("Album Selection")}</h2>
      </div>

      <div class="mb-6 ml-16 flex items-end gap-2 max-w-xl">
        <div class="relative flex-1" phx-hook="ClickOutside" id="search-container" data-event="clear_search_results">
          <.form for={@search_form} id="album-search-form" phx-change="search_albums" phx-submit="search_albums">
            <.input
              field={@search_form[:query]}
              type="text"
              placeholder={gettext("Search Spotify albums...")}
              class="w-full rounded-lg px-4 py-3 text-white placeholder-gray-400 focus:border-purple-500 focus:ring-2 focus:ring-purple-500 focus:ring-opacity-50"
              style="background-color: var(--color-dark-800); border-color: var(--color-dark-700);"
              error_class="border-red-400 focus:border-red-500 focus:ring focus:ring-red-300"
              phx-debounce="300"
            />
          </.form>

          <%= if @search_albums.loading do %>
            <div class="absolute top-full left-0 right-0 z-50 mt-2 bg-gray-800 rounded-lg shadow-lg border border-gray-700 p-4">
              <div class="flex items-center justify-center space-x-3">
                <div class="animate-spin rounded-full h-5 w-5 border-2 border-purple-400 border-t-transparent"></div>
                <span class="text-gray-300 text-sm">{gettext("Searching albums...")}</span>
              </div>
            </div>
          <% end %>

          <%= if @search_albums.ok? && length(@search_albums.result) > 0 do %>
            <div class="absolute top-full left-0 right-0 z-50 mt-2 bg-gray-800 rounded-lg shadow-lg border border-gray-700 max-h-80 overflow-y-auto">
              <%= for album <- @search_albums.result do %>
                <div
                  class="p-3 cursor-pointer hover:bg-gray-600 transition-colors first:rounded-t-lg last:rounded-b-lg"
                  style="background-color: var(--color-dark-800);"
                  phx-click="select_album"
                  phx-value-album_id={Map.get(album.provider_ids, :spotify)}
                >
                  <AlbumTrackDisplay.album_display album={album} size="md" show_metadata={true} class="text-primary-300" />
                </div>
              <% end %>
            </div>
          <% end %>
        </div>

        <div class="fieldset mb-2">
          <button
            type="button"
            phx-click="open_random_modal"
            class="flex-shrink-0 flex items-center space-x-2 px-3 py-3 bg-purple-600/20 hover:bg-purple-600/40 border border-purple-500/50 text-purple-300 rounded-lg transition-colors text-sm font-medium whitespace-nowrap"
            title={gettext("Pick a random album")}
          >
            <svg class="w-4 h-4" fill="currentColor" viewBox="0 0 20 20">
              <path
                fill-rule="evenodd"
                d="M10.293 15.707a1 1 0 010-1.414L14.586 10l-4.293-4.293a1 1 0 111.414-1.414l5 5a1 1 0 010 1.414l-5 5a1 1 0 01-1.414 0z"
                clip-rule="evenodd"
              />
              <path
                fill-rule="evenodd"
                d="M4.293 15.707a1 1 0 010-1.414L8.586 10 4.293 5.707a1 1 0 011.414-1.414l5 5a1 1 0 010 1.414l-5 5a1 1 0 01-1.414 0z"
                clip-rule="evenodd"
              />
            </svg>
            <span class="hidden sm:inline">{gettext("Random")}</span>
          </button>
        </div>
      </div>

      <%= if @selected_album.ok? && @selected_album.result do %>
        <div class="mt-6">
          <div class="rounded-xl overflow-hidden ml-16 relative" style="background-color: var(--color-dark-900);">
            <%= if @selected_album.result.cover_url do %>
              <div
                class="absolute inset-0"
                style={"background-image: url('#{@selected_album.result.cover_url}'); background-size: cover; background-position: center; background-repeat: no-repeat; filter: blur(15px); transform: scale(1.2);"}
              >
              </div>
            <% else %>
              <div
                class="absolute inset-0"
                style="background: linear-gradient(135deg, var(--color-primary-600) 0%, var(--color-primary-800) 100%);"
              >
              </div>
            <% end %>
            <div class="absolute inset-0 bg-gradient-to-b from-black/70 via-black/80 to-black/90"></div>

            <div class="relative z-10 p-6 flex items-start">
              <div class="flex items-start space-x-6">
                <div class="flex-shrink-0">
                  <%= if @selected_album.result.cover_url do %>
                    <img
                      src={@selected_album.result.cover_url}
                      alt={@selected_album.result.name}
                      class="w-32 h-32 rounded-lg shadow-2xl border-2 border-white/10"
                    />
                  <% else %>
                    <div class="w-32 h-32 bg-gradient-primary-diagonal rounded-lg flex items-center justify-center shadow-2xl border-2 border-white/10">
                      <svg class="w-16 h-16 text-white/60" fill="currentColor" viewBox="0 0 20 20">
                        <path d="M18 3a1 1 0 00-1.196-.98L3 6.687a1 1 0 000 1.838l4.49 1.497L9.5 14.75a1 1 0 001.838 0L15.014 10H18a1 1 0 001-1V4a1 1 0 00-1-1z" />
                      </svg>
                    </div>
                  <% end %>
                </div>
                <div>
                  <div class="flex items-center gap-2 mb-1">
                    <h3 class="text-2xl font-bold text-white">{@selected_album.result.name}</h3>
                    <%= if @selected_album.result.explicit do %>
                      <span class="inline-flex items-center px-1.5 py-0.5 rounded text-xs font-bold bg-gray-500 text-white shrink-0">
                        E
                      </span>
                    <% end %>
                  </div>
                  <p class="text-white text-lg font-semibold mb-3">{@selected_album.result.artist}</p>
                  <div class="flex items-center space-x-6 text-white/90 text-sm">
                    <div class="flex items-center space-x-2">
                      <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          stroke-width="2"
                          d="M9 19V6l12-3v13M9 19c0 1.105-1.343 2-3 2s-3-.895-3-2 1.343-2 3-2 3 .895 3 2zm12-3c0 1.105-1.343 2-3 2s-3-.895-3-2 1.343-2 3-2 3 .895 3 2zM9 10l12-3"
                        />
                      </svg>
                      <span>{@selected_album.result.total_tracks} {gettext("tracks")}</span>
                    </div>
                    <div class="flex items-center space-x-2">
                      <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          stroke-width="2"
                          d="M12 8v4l3 3m6-3a9 9 0 11-18 0 9 9 0 0118 0z"
                        />
                      </svg>
                      <span>
                        {total_ms = @selected_album.result.tracks |> Enum.map(&(&1.duration_ms || 0)) |> Enum.sum()
                        total_minutes = div(total_ms, 60_000)
                        "#{total_minutes} #{gettext("min")}"}
                      </span>
                    </div>
                    <div class="flex items-center space-x-2">
                      <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          stroke-width="2"
                          d="M8 7V3m8 4V3m-9 8h10M5 21h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z"
                        />
                      </svg>
                      <span>
                        {if @selected_album.result.release_date,
                          do: @selected_album.result.release_date.year,
                          else: gettext("Unknown")}
                      </span>
                    </div>
                  </div>
                </div>
              </div>
            </div>

            <div class="relative z-10 p-6 border-t border-white/10">
              <div class="space-y-1 max-h-64 overflow-y-auto">
                <%= for {track, index} <- Enum.with_index(@selected_album.result.tracks) do %>
                  <% skipped = interlude?(track, @interlude_skip, @interlude_threshold_s) %>
                  <div class="rounded-lg p-3 hover:bg-white/5 transition-colors" style="background-color: rgba(0, 0, 0, 0.3);">
                    <div class={["flex items-center space-x-3", skipped && "opacity-50"]}>
                      <span class="text-sm text-gray-300 w-6 text-right">{index + 1}</span>
                      <div class="flex items-center gap-1.5 flex-1 min-w-0">
                        <h5 class="font-medium text-white truncate text-sm">{track.name}</h5>
                        <%= if Map.get(track, :explicit) do %>
                          <span class="inline-flex items-center px-1 py-0.5 rounded text-xs font-bold bg-gray-500 text-white shrink-0">
                            E
                          </span>
                        <% end %>
                        <%= if skipped do %>
                          <span class="inline-flex items-center px-1.5 py-0.5 rounded text-xs font-medium bg-purple-600/30 text-purple-200 shrink-0">
                            {gettext("no vote")}
                          </span>
                        <% end %>
                      </div>
                      <span class="text-sm text-gray-300">{PremiereEcouteCore.Duration.timer(track.duration_ms)}</span>
                    </div>
                  </div>
                <% end %>
              </div>
            </div>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  # ---------------------------------------------------------------------------
  # Random album pick modal
  # ---------------------------------------------------------------------------

  @doc "Renders the full-screen modal for picking a random album from the pool."
  attr :picks_empty, :boolean, required: true
  attr :pick_spinning, :boolean, required: true
  attr :random_pick, :any, default: nil

  @spec random_album_modal(map()) :: Phoenix.LiveView.Rendered.t()
  def random_album_modal(assigns) do
    ~H"""
    <.modal id="random-album-modal" show on_cancel="close_random_modal" size="lg">
      <:header>
        <div>
          <div>{gettext("Random Album Pick")}</div>
          <div class="text-sm text-base-content/50 font-normal">{gettext("Spin to pick a random album from your list")}</div>
        </div>
      </:header>
      <div>
        <%= cond do %>
          <% @picks_empty -> %>
            <div class="text-center py-10">
              <div class="text-4xl mb-3">🎲</div>
              <p class="text-gray-400 mb-1">{gettext("Your pick list is empty.")}</p>
              <p class="text-gray-500 text-sm">{gettext("Add albums from the pick management page.")}</p>
            </div>
          <% @random_pick != nil -> %>
            <div class="text-center">
              <div class="flex items-center space-x-4 p-4 rounded-xl bg-purple-600/10 border border-purple-500/30 mx-auto max-w-sm mb-5">
                <%= if @random_pick.cover_url do %>
                  <.cover src={@random_pick.cover_url} alt={@random_pick.name} class="w-20 h-20 rounded-lg shadow-lg flex-shrink-0" />
                <% else %>
                  <div class="w-20 h-20 rounded-lg bg-purple-900/50 flex items-center justify-center flex-shrink-0">
                    <svg class="w-8 h-8 text-purple-400" fill="currentColor" viewBox="0 0 20 20">
                      <path d="M18 3a1 1 0 00-1.196-.98L3 6.687a1 1 0 000 1.838l4.49 1.497L9.5 14.75a1 1 0 001.838 0L15.014 10H18a1 1 0 001-1V4a1 1 0 00-1-1z" />
                    </svg>
                  </div>
                <% end %>
                <div class="text-left">
                  <p class="font-bold text-white text-lg leading-tight">{@random_pick.name}</p>
                  <p class="text-gray-300 text-sm">{@random_pick.artist}</p>
                  <%= if @random_pick.source == :viewer && @random_pick.submitter && @random_pick.submitter != "" do %>
                    <p class="text-purple-400 text-xs mt-1">{gettext("Submitted by")} {@random_pick.submitter}</p>
                  <% end %>
                </div>
              </div>
              <div class="flex items-center justify-center gap-3">
                <button
                  type="button"
                  phx-click="use_random_album"
                  class="px-5 py-2.5 rounded-xl font-semibold text-white bg-gradient-to-r from-purple-600 to-pink-600 hover:from-purple-500 hover:to-pink-500 transition-all duration-200 shadow-lg"
                >
                  {gettext("Use this album")}
                </button>
                <button
                  type="button"
                  phx-click="spin_wheel"
                  class="px-4 py-2.5 rounded-xl font-medium text-purple-300 border border-purple-500/50 hover:bg-purple-600/20 transition-colors"
                >
                  {gettext("Spin again")}
                </button>
              </div>
            </div>
          <% @pick_spinning -> %>
            <div class="flex flex-col items-center justify-center py-10 space-y-4">
              <div class="animate-spin rounded-full h-12 w-12 border-4 border-purple-400 border-t-transparent"></div>
              <p class="text-purple-400 text-sm animate-pulse">{gettext("Spinning...")}</p>
            </div>
          <% true -> %>
            <div class="text-center py-10">
              <button
                type="button"
                phx-click="spin_wheel"
                class="px-8 py-3 rounded-xl font-bold text-white bg-gradient-to-r from-purple-600 to-pink-600 hover:from-purple-500 hover:to-pink-500 transition-all duration-200 shadow-lg text-lg"
              >
                🎲 {gettext("Spin!")}
              </button>
            </div>
        <% end %>
      </div>

      <div class="px-6 pb-5 pt-3 border-t border-white/10 flex justify-end">
        <.link
          navigate={~p"/sessions/pick/albums"}
          class="inline-flex items-center space-x-1.5 text-sm text-purple-400 hover:text-purple-300 transition-colors"
          onclick="event.stopPropagation()"
        >
          <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
            <path
              stroke-linecap="round"
              stroke-linejoin="round"
              stroke-width="2"
              d="M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 002.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 001.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 00-1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 00-2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 00-2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 00-1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 001.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065z"
            />
            <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M15 12a3 3 0 11-6 0 3 3 0 016 0z" />
          </svg>
          <span>{gettext("Manage picks")}</span>
        </.link>
      </div>
    </.modal>
    """
  end

  # ---------------------------------------------------------------------------
  # Step 2B: Playlist selection
  # ---------------------------------------------------------------------------

  @doc "Renders the playlist dropdown and selected playlist info card."
  attr :user_playlists, :any, required: true
  attr :selected_playlist, :any, required: true

  @spec playlist_step(map()) :: Phoenix.LiveView.Rendered.t()
  def playlist_step(assigns) do
    ~H"""
    <div class="mb-8 relative" id="step-2">
      <div class="flex items-center mb-6">
        <div
          id="step-circle-2"
          class="w-12 h-12 rounded-full text-white flex items-center justify-center text-lg font-bold mr-4 relative z-10 shadow-xl transition-all duration-500 bg-gray-600 ring-4 ring-gray-500/20"
        >
          2
        </div>
        <h2 class="text-2xl font-semibold text-white">{gettext("Playlist Selection")}</h2>
      </div>

      <%= if @user_playlists.loading do %>
        <div class="ml-16 flex items-center justify-center space-x-3 p-8">
          <div class="animate-spin rounded-full h-8 w-8 border-2 border-emerald-400 border-t-transparent"></div>
          <span class="text-gray-300">{gettext("Loading your playlists...")}</span>
        </div>
      <% end %>

      <%= if @user_playlists.ok? && length(@user_playlists.result) > 0 do %>
        <div class="ml-16 max-w-lg">
          <form phx-change="select_playlist">
            <select
              name="playlist_id"
              class="w-full rounded-lg px-4 py-3 text-white focus:border-emerald-500 focus:ring-2 focus:ring-emerald-500 focus:ring-opacity-50"
              style="background-color: var(--color-dark-800); border-color: var(--color-dark-700);"
            >
              <option value="" disabled selected>{gettext("Choose a playlist...")}</option>
              <%= for playlist <- @user_playlists.result do %>
                <option value={playlist.playlist_id}>{playlist.title} - {String.capitalize(to_string(playlist.provider))}</option>
              <% end %>
            </select>
          </form>
        </div>
      <% end %>

      <%= if @selected_playlist.ok? && @selected_playlist.result do %>
        <div class="mt-6">
          <div class="rounded-xl overflow-hidden ml-16 relative" style="background-color: var(--color-dark-900);">
            <%= if @selected_playlist.result.cover_url do %>
              <div
                class="absolute inset-0"
                style={"background-image: url('#{@selected_playlist.result.cover_url}'); background-size: cover; background-position: center; background-repeat: no-repeat; filter: blur(15px); transform: scale(1.2);"}
              >
              </div>
            <% else %>
              <div
                class="absolute inset-0"
                style="background: linear-gradient(135deg, var(--color-primary-600) 0%, var(--color-primary-800) 100%);"
              >
              </div>
            <% end %>
            <div class="absolute inset-0 bg-gradient-to-b from-black/70 via-black/80 to-black/90"></div>
            <div class="relative z-10 p-6 h-48 flex items-center">
              <div class="flex items-center space-x-6">
                <div class="flex-shrink-0">
                  <%= if @selected_playlist.result.cover_url do %>
                    <img
                      src={@selected_playlist.result.cover_url}
                      alt={@selected_playlist.result.title}
                      class="w-32 h-32 rounded-lg shadow-2xl border-2 border-white/10"
                    />
                  <% else %>
                    <div class="w-32 h-32 bg-gradient-primary-diagonal rounded-lg flex items-center justify-center shadow-2xl border-2 border-white/10">
                      <svg class="w-16 h-16 text-white/60" fill="currentColor" viewBox="0 0 20 20">
                        <path d="M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z" />
                      </svg>
                    </div>
                  <% end %>
                </div>
                <div>
                  <h3 class="text-2xl font-bold text-white mb-1">{@selected_playlist.result.title}</h3>
                  <p class="text-white text-lg font-semibold mb-3">
                    {String.capitalize(to_string(@selected_playlist.result.provider))} {gettext("playlist")}
                  </p>
                  <div class="flex items-center space-x-6 text-white/90 text-sm">
                    <%= if @selected_playlist.result.track_count && @selected_playlist.result.track_count > 0 do %>
                      <div class="flex items-center space-x-2">
                        <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                          <path
                            stroke-linecap="round"
                            stroke-linejoin="round"
                            stroke-width="2"
                            d="M9 19V6l12-3v13M9 19c0 1.105-1.343 2-3 2s-3-.895-3-2 1.343-2 3-2 3 .895 3 2zm12-3c0 1.105-1.343 2-3 2s-3-.895-3-2 1.343-2 3-2 3 .895 3 2zM9 10l12-3"
                          />
                        </svg>
                        <span>{@selected_playlist.result.track_count} {gettext("tracks")}</span>
                      </div>
                    <% end %>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  # ---------------------------------------------------------------------------
  # Step 2C: Track selection
  # ---------------------------------------------------------------------------

  @doc "Renders the track search input, results dropdown, and selected track info card."
  attr :selected_track, :any, required: true
  attr :search_tracks, :any, required: true
  attr :search_form, :any, required: true

  @spec track_step(map()) :: Phoenix.LiveView.Rendered.t()
  def track_step(assigns) do
    ~H"""
    <div class="mb-8 relative" id="step-2">
      <div class="flex items-center mb-6">
        <div
          id="step-circle-2"
          class="w-12 h-12 rounded-full text-white flex items-center justify-center text-lg font-bold mr-4 relative z-10 shadow-xl transition-all duration-500 bg-gray-600 ring-4 ring-gray-500/20"
        >
          2
        </div>
        <h2 class="text-2xl font-semibold text-white">{gettext("Track Selection")}</h2>
      </div>

      <div class="mb-6 relative ml-16" phx-hook="ClickOutside" id="track-search-container" data-event="clear_search_results">
        <div class="flex items-end gap-2">
          <.form for={@search_form} id="track-search-form" phx-change="search_tracks" phx-submit="search_tracks" class="flex-1">
            <.input
              field={@search_form[:query]}
              type="text"
              placeholder={gettext("Search Spotify tracks...")}
              class="w-full rounded-lg px-4 py-3 text-white placeholder-gray-400 focus:border-cyan-500 focus:ring-2 focus:ring-cyan-500 focus:ring-opacity-50"
              style="background-color: var(--color-dark-800); border-color: var(--color-dark-700);"
              error_class="border-red-400 focus:border-red-500 focus:ring focus:ring-red-300"
              phx-debounce="300"
            />
          </.form>
          <div class="fieldset mb-2">
            <button
              type="button"
              phx-click="fetch_currently_playing"
              class="flex-shrink-0 flex items-center space-x-2 px-3 py-3 bg-cyan-600/20 hover:bg-cyan-600/40 border border-cyan-500/50 text-cyan-300 rounded-lg transition-colors text-sm font-medium whitespace-nowrap"
              title={gettext("Use currently playing")}
            >
              <svg class="w-4 h-4" fill="currentColor" viewBox="0 0 20 20">
                <path
                  fill-rule="evenodd"
                  d="M10 18a8 8 0 100-16 8 8 0 000 16zM9.555 7.168A1 1 0 008 8v4a1 1 0 001.555.832l3-2a1 1 0 000-1.664l-3-2z"
                  clip-rule="evenodd"
                />
              </svg>
              <span class="hidden sm:inline">{gettext("Currently playing")}</span>
            </button>
          </div>
        </div>

        <%= if @search_tracks.loading do %>
          <div class="absolute top-full left-0 right-0 z-50 mt-2 bg-gray-800 rounded-lg shadow-lg border border-gray-700 p-4">
            <div class="flex items-center justify-center space-x-3">
              <div class="animate-spin rounded-full h-5 w-5 border-2 border-cyan-400 border-t-transparent"></div>
              <span class="text-gray-300 text-sm">{gettext("Searching tracks...")}</span>
            </div>
          </div>
        <% end %>

        <%= if @search_tracks.ok? && length(@search_tracks.result) > 0 do %>
          <div class="absolute top-full left-0 right-0 z-50 mt-2 bg-gray-800 rounded-lg shadow-lg border border-gray-700 max-h-80 overflow-y-auto">
            <%= for track <- @search_tracks.result do %>
              <div
                class="p-3 cursor-pointer hover:bg-gray-600 transition-colors first:rounded-t-lg last:rounded-b-lg flex items-center space-x-3"
                style="background-color: var(--color-dark-800);"
                phx-click="select_track"
                phx-value-track_id={Map.get(track.provider_ids, :spotify)}
              >
                <%= if track.cover_url do %>
                  <.cover src={track.cover_url} class="w-10 h-10 rounded flex-shrink-0" />
                <% end %>
                <div class="flex-1 min-w-0">
                  <p class="text-white font-medium truncate">{track.name}</p>
                  <p class="text-gray-400 text-sm truncate">{track.artist}</p>
                </div>
                <span class="text-gray-400 text-xs flex-shrink-0">{PremiereEcouteCore.Duration.timer(track.duration_ms)}</span>
              </div>
            <% end %>
          </div>
        <% end %>
      </div>

      <%= if @selected_track.ok? && @selected_track.result do %>
        <div class="mt-6">
          <div class="rounded-xl overflow-hidden ml-16 relative" style="background-color: var(--color-dark-900);">
            <%= if @selected_track.result.cover_url do %>
              <div
                class="absolute inset-0"
                style={"background-image: url('#{@selected_track.result.cover_url}'); background-size: cover; background-position: center; background-repeat: no-repeat; filter: blur(15px); transform: scale(1.2);"}
              >
              </div>
            <% else %>
              <div
                class="absolute inset-0"
                style="background: linear-gradient(135deg, var(--color-primary-600) 0%, var(--color-primary-800) 100%);"
              >
              </div>
            <% end %>
            <div class="absolute inset-0 bg-gradient-to-b from-black/70 via-black/80 to-black/90"></div>
            <div class="relative z-10 p-6 h-40 flex items-center">
              <div class="flex items-center space-x-6">
                <div class="flex-shrink-0">
                  <%= if @selected_track.result.cover_url do %>
                    <img
                      src={@selected_track.result.cover_url}
                      alt={@selected_track.result.name}
                      class="w-24 h-24 rounded-lg shadow-2xl border-2 border-white/10"
                    />
                  <% else %>
                    <div class="w-24 h-24 bg-gradient-primary-diagonal rounded-lg flex items-center justify-center shadow-2xl">
                      <svg class="w-12 h-12 text-white/60" fill="currentColor" viewBox="0 0 20 20">
                        <path d="M18 3a1 1 0 00-1.196-.98L3 6.687a1 1 0 000 1.838l4.49 1.497L9.5 14.75a1 1 0 001.838 0L15.014 10H18a1 1 0 001-1V4a1 1 0 00-1-1z" />
                      </svg>
                    </div>
                  <% end %>
                </div>
                <div>
                  <h3 class="text-2xl font-bold text-white mb-1">{@selected_track.result.name}</h3>
                  <p class="text-white text-lg font-semibold mb-2">{@selected_track.result.artist}</p>
                  <p class="text-white/70 text-sm">{PremiereEcouteCore.Duration.timer(@selected_track.result.duration_ms)}</p>
                </div>
              </div>
            </div>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  # ---------------------------------------------------------------------------
  # Step 2D: Clip (YouTube) selection
  # ---------------------------------------------------------------------------

  @doc "Renders the YouTube video search input, results dropdown, and selected video info card."
  attr :selected_clip_video, :any, required: true
  attr :search_clip_videos, :any, required: true
  attr :clip_search_form, :any, required: true
  attr :resolved_clip_single, :any, required: true

  @spec clip_step(map()) :: Phoenix.LiveView.Rendered.t()
  def clip_step(assigns) do
    ~H"""
    <div class="mb-8 relative" id="step-2">
      <div class="flex items-center mb-6">
        <div
          id="step-circle-2"
          class="w-12 h-12 rounded-full text-white flex items-center justify-center text-lg font-bold mr-4 relative z-10 shadow-xl transition-all duration-500 bg-gray-600 ring-4 ring-gray-500/20"
        >
          2
        </div>
        <h2 class="text-2xl font-semibold text-white">{gettext("Clip Selection")}</h2>
      </div>

      <div class="mb-6 relative ml-16" phx-hook="ClickOutside" id="clip-search-container" data-event="clear_search_results">
        <.form
          for={@clip_search_form}
          id="clip-search-form"
          phx-change="search_clip_videos"
          phx-submit="search_clip_videos"
        >
          <.input
            field={@clip_search_form[:query]}
            type="text"
            placeholder={gettext("Search YouTube videos...")}
            class="w-full rounded-lg px-4 py-3 text-white placeholder-gray-400 focus:border-red-500 focus:ring-2 focus:ring-red-500 focus:ring-opacity-50"
            style="background-color: var(--color-dark-800); border-color: var(--color-dark-700);"
            error_class="border-red-400 focus:border-red-500 focus:ring focus:ring-red-300"
            phx-debounce="300"
          />
        </.form>

        <%= if @search_clip_videos.loading do %>
          <div class="absolute top-full left-0 right-0 z-50 mt-2 bg-gray-800 rounded-lg shadow-lg border border-gray-700 p-4">
            <div class="flex items-center justify-center space-x-3">
              <div class="animate-spin rounded-full h-5 w-5 border-2 border-red-400 border-t-transparent"></div>
              <span class="text-gray-300 text-sm">{gettext("Searching videos...")}</span>
            </div>
          </div>
        <% end %>

        <%= if @search_clip_videos.ok? && length(@search_clip_videos.result) > 0 do %>
          <div class="absolute top-full left-0 right-0 z-50 mt-2 bg-gray-800 rounded-lg shadow-lg border border-gray-700 max-h-80 overflow-y-auto">
            <%= for video <- @search_clip_videos.result do %>
              <div
                class="p-3 cursor-pointer hover:bg-gray-600 transition-colors first:rounded-t-lg last:rounded-b-lg flex items-center space-x-3"
                style="background-color: var(--color-dark-800);"
                phx-click="select_clip_video"
                phx-value-video_id={video.id}
              >
                <%= if video.thumbnail_url do %>
                  <img src={video.thumbnail_url} class="w-16 h-10 object-cover rounded flex-shrink-0" />
                <% end %>
                <div class="flex-1 min-w-0">
                  <p class="text-white font-medium truncate">{video.title}</p>
                  <p class="text-gray-400 text-sm truncate">{video.channel_title}</p>
                </div>
              </div>
            <% end %>
          </div>
        <% end %>
      </div>

      <%= if @selected_clip_video.ok? && @selected_clip_video.result do %>
        <div class="mt-6" id="selected-clip-video">
          <div class="rounded-xl overflow-hidden ml-16 relative" style="background-color: var(--color-dark-900);">
            <div class="absolute inset-0 bg-gradient-to-b from-black/70 via-black/80 to-black/90"></div>
            <div class="relative z-10 p-6 h-40 flex items-center">
              <div class="flex items-center space-x-6">
                <div class="flex-shrink-0">
                  <%= if @selected_clip_video.result.thumbnail_url do %>
                    <img
                      src={@selected_clip_video.result.thumbnail_url}
                      alt={@selected_clip_video.result.title}
                      class="w-24 h-24 object-cover rounded-lg shadow-2xl border-2 border-white/10"
                    />
                  <% else %>
                    <div class="w-24 h-24 bg-gradient-primary-diagonal rounded-lg flex items-center justify-center shadow-2xl">
                      <svg class="w-12 h-12 text-white/60" fill="currentColor" viewBox="0 0 20 20">
                        <path d="M2 6a2 2 0 012-2h8a2 2 0 012 2v8a2 2 0 01-2 2H4a2 2 0 01-2-2V6zm14.553 1.106A1 1 0 0016 8v4a1 1 0 00.553.894l2 1A1 1 0 0020 13V7a1 1 0 00-1.447-.894l-2 1z" />
                      </svg>
                    </div>
                  <% end %>
                </div>
                <div>
                  <h3 class="text-2xl font-bold text-white mb-1">{@selected_clip_video.result.title}</h3>
                  <p class="text-white text-lg font-semibold mb-2">{@selected_clip_video.result.channel_title}</p>
                </div>
              </div>
            </div>
          </div>
        </div>

        <div class="mt-4 ml-16" id="resolved-clip-single">
          <%= if @resolved_clip_single.loading do %>
            <div class="flex items-center space-x-3 text-gray-400 text-sm">
              <div class="animate-spin rounded-full h-4 w-4 border-2 border-red-400 border-t-transparent"></div>
              <span>{gettext("Checking this video against Spotify...")}</span>
            </div>
          <% end %>

          <%= if @resolved_clip_single.ok? && @resolved_clip_single.result do %>
            <div class="rounded-lg p-3 flex items-center space-x-3 border border-green-500/30 bg-green-500/10">
              <img
                :if={@resolved_clip_single.result.cover_url}
                src={@resolved_clip_single.result.cover_url}
                alt={@resolved_clip_single.result.name}
                class="w-12 h-12 object-cover rounded shadow-lg flex-shrink-0"
              />
              <div class="min-w-0">
                <p class="text-green-400 text-xs font-semibold uppercase tracking-wide mb-0.5">
                  {gettext("Matched on Spotify")}
                </p>
                <p class="text-white font-medium truncate">{@resolved_clip_single.result.name}</p>
                <p class="text-gray-400 text-sm truncate">
                  {@resolved_clip_single.result.artist && @resolved_clip_single.result.artist.name}
                </p>
              </div>
            </div>
          <% end %>

          <%= if @resolved_clip_single.failed do %>
            <div class="rounded-lg p-3 flex items-center space-x-3 border border-yellow-500/30 bg-yellow-500/10">
              <svg class="w-5 h-5 text-yellow-400 flex-shrink-0" fill="currentColor" viewBox="0 0 20 20">
                <path
                  fill-rule="evenodd"
                  d="M8.257 3.099c.765-1.36 2.722-1.36 3.486 0l5.58 9.92c.75 1.334-.213 2.98-1.742 2.98H4.42c-1.53 0-2.493-1.646-1.743-2.98l5.58-9.92zM11 13a1 1 0 11-2 0 1 1 0 012 0zm-1-8a1 1 0 00-1 1v3a1 1 0 002 0V6a1 1 0 00-1-1z"
                  clip-rule="evenodd"
                />
              </svg>
              <p class="text-yellow-100 text-sm">
                {gettext("No Spotify match. Try another video.")}
              </p>
            </div>
          <% end %>
        </div>
      <% end %>
    </div>
    """
  end

  # ---------------------------------------------------------------------------
  # Step 2E: Free mode session name
  # ---------------------------------------------------------------------------

  @doc "Renders the session name input for free mode."
  attr :free_session_name, :string, required: true

  @spec free_step(map()) :: Phoenix.LiveView.Rendered.t()
  def free_step(assigns) do
    ~H"""
    <div class="mb-8 relative" id="step-2">
      <div class="flex items-center mb-6">
        <div
          id="step-circle-2"
          class="w-12 h-12 rounded-full text-white flex items-center justify-center text-lg font-bold mr-4 relative z-10 shadow-xl transition-all duration-500 bg-gray-600 ring-4 ring-gray-500/20"
        >
          2
        </div>
        <h2 class="text-2xl font-semibold text-white">{gettext("Session Name")}</h2>
      </div>
      <div class="ml-16 max-w-lg space-y-4">
        <form phx-change="update_free_session_name">
          <input
            type="text"
            name="name"
            value={@free_session_name}
            placeholder={gettext("Session name")}
            phx-debounce="300"
            class="w-full rounded-lg px-4 py-3 text-white placeholder-gray-400 focus:border-amber-500 focus:ring-2 focus:ring-amber-500 focus:ring-opacity-50"
            style="background-color: var(--color-dark-800); border-color: var(--color-dark-700);"
          />
        </form>
      </div>
    </div>
    """
  end

  # ---------------------------------------------------------------------------
  # Step 3: Vote options
  # ---------------------------------------------------------------------------

  @doc "Renders the vote format dropdown and (for free mode) chat/poll mode selector."
  attr :vote_options_preset, :string, default: nil
  attr :source_type, :string, default: nil
  attr :free_vote_mode, :string, default: nil

  @spec vote_options_step(map()) :: Phoenix.LiveView.Rendered.t()
  def vote_options_step(assigns) do
    ~H"""
    <div class="mb-8 relative" id="step-3">
      <div class="flex items-center mb-6">
        <div
          id="step-circle-3"
          class="w-12 h-12 rounded-full text-white flex items-center justify-center text-lg font-bold mr-4 relative z-10 shadow-xl transition-all duration-500 bg-gray-600 ring-4 ring-gray-500/20"
        >
          3
        </div>
        <h2 class="text-2xl font-semibold text-white">{gettext("Options")}</h2>
      </div>

      <div class="ml-16">
        <div class="flex items-center space-x-4">
          <form id="vote-options-preset-form" phx-change="vote_options_preset_change">
            <select
              name="preset"
              class="rounded-lg px-3 py-2 text-white text-sm focus:border-purple-500 focus:ring-1 focus:ring-purple-500 focus:ring-opacity-50 border-0"
              style="background-color: var(--color-dark-800);"
            >
              <option value="" disabled={@vote_options_preset != nil} selected={@vote_options_preset == nil}>
                {gettext("Choose vote format...")}
              </option>
              <option value="0-10" selected={@vote_options_preset == "0-10"}>{gettext("0-10 Rating")}</option>
              <option value="1-5" selected={@vote_options_preset == "1-5"}>{gettext("1-5 Rating")}</option>
              <option value="67" selected={@vote_options_preset == "1-5"}>{"Six seveeeen!"}</option>
              <option value="smash-pass" selected={@vote_options_preset == "smash-pass"}>{"Smash or Pass"}</option>
            </select>
          </form>

          <%= if @vote_options_preset && @vote_options_preset != "" do %>
            <div class="flex flex-wrap gap-1.5">
              <%= for option <- PremiereEcoute.Sessions.ListeningSession.vote_options(@vote_options_preset) do %>
                <span class="inline-flex items-center px-2.5 py-1 rounded-full text-xs font-medium bg-purple-600/15 text-purple-300 border border-purple-600/25 hover:bg-purple-600/25 transition-colors">
                  {option}
                </span>
              <% end %>
            </div>
          <% else %>
            <div class="text-gray-500 text-sm">{gettext("Select a format to see options")}</div>
          <% end %>
        </div>

        <%= if @source_type == "free" && @vote_options_preset && @vote_options_preset != "" do %>
          <% opts = PremiereEcoute.Sessions.ListeningSession.vote_options(@vote_options_preset) %>
          <% poll_allowed = length(opts) <= 5 %>
          <div class="mt-4 flex items-center gap-3">
            <button
              type="button"
              phx-click="select_free_vote_mode"
              phx-value-mode="chat"
              class={[
                "px-4 py-2 rounded-lg text-sm font-medium border transition-colors",
                if(@free_vote_mode == "chat",
                  do: "bg-purple-600/30 border-purple-500 text-purple-200",
                  else: "bg-transparent border-gray-600 text-gray-400 hover:border-gray-400"
                )
              ]}
            >
              {gettext("Chat")}
            </button>
            <button
              type="button"
              phx-click={if poll_allowed, do: "select_free_vote_mode"}
              phx-value-mode="poll"
              disabled={!poll_allowed}
              class={[
                "px-4 py-2 rounded-lg text-sm font-medium border transition-colors",
                if(!poll_allowed,
                  do: "opacity-40 cursor-not-allowed bg-transparent border-gray-700 text-gray-600",
                  else:
                    if(@free_vote_mode == "poll",
                      do: "bg-amber-600/30 border-amber-500 text-amber-200",
                      else: "bg-transparent border-gray-600 text-gray-400 hover:border-gray-400"
                    )
                )
              ]}
            >
              {gettext("Twitch Poll")}
              <%= if !poll_allowed do %>
                <span class="ml-1 text-xs">{gettext("(≤ 5 options only)")}</span>
              <% end %>
            </button>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  # ---------------------------------------------------------------------------
  # Autostart toggle
  # ---------------------------------------------------------------------------

  @doc "Renders the autostart toggle option"
  attr :autostart, :boolean, required: true

  @spec autostart_toggle(map()) :: Phoenix.LiveView.Rendered.t()
  def autostart_toggle(assigns) do
    ~H"""
    <div class="flex items-center space-x-3 px-4 py-3 bg-gray-900/50 rounded-lg border border-gray-700">
      <button
        type="button"
        phx-click="toggle_autostart"
        class={[
          "relative inline-flex h-6 w-11 flex-shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors",
          if(@autostart, do: "bg-purple-600", else: "bg-gray-700")
        ]}
      >
        <span class={[
          "pointer-events-none inline-block h-5 w-5 transform rounded-full bg-white shadow ring-0 transition duration-200 ease-in-out",
          if(@autostart, do: "translate-x-5", else: "translate-x-0")
        ]} />
      </button>
      <div class="flex-1">
        <label class="text-sm font-medium text-gray-200 cursor-pointer">
          {gettext("Auto-start first track")}
        </label>
        <p class="text-xs text-gray-400 mt-0.5">
          {gettext("Automatically play the first track 1 second after session starts")}
        </p>
      </div>
    </div>
    """
  end

  @doc "Renders the album vote toggle: viewers cast a single vote for the whole album instead of one per track"
  attr :album_vote, :boolean, required: true

  @spec album_vote_toggle(map()) :: Phoenix.LiveView.Rendered.t()
  def album_vote_toggle(assigns) do
    ~H"""
    <div class="flex items-center space-x-3 px-4 py-3 bg-gray-900/50 rounded-lg border border-gray-700">
      <button
        type="button"
        phx-click="toggle_album_vote"
        class={[
          "relative inline-flex h-6 w-11 flex-shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors",
          if(@album_vote, do: "bg-purple-600", else: "bg-gray-700")
        ]}
      >
        <span class={[
          "pointer-events-none inline-block h-5 w-5 transform rounded-full bg-white shadow ring-0 transition duration-200 ease-in-out",
          if(@album_vote, do: "translate-x-5", else: "translate-x-0")
        ]} />
      </button>
      <div class="flex-1">
        <label class="text-sm font-medium text-gray-200 cursor-pointer">
          {gettext("Vote for the whole album")}
        </label>
        <p class="text-xs text-gray-400 mt-0.5">
          {gettext(
            "Viewers cast a single vote for the album, open during the whole session, instead of one vote per track. Their first vote counts."
          )}
        </p>
      </div>
    </div>
    """
  end

  @doc "Renders the toggle creating a Twitch stream marker at each track change"
  attr :twitch_markers, :boolean, required: true

  @spec twitch_markers_toggle(map()) :: Phoenix.LiveView.Rendered.t()
  def twitch_markers_toggle(assigns) do
    ~H"""
    <div class="flex items-center space-x-3 px-4 py-3 bg-gray-900/50 rounded-lg border border-gray-700">
      <button
        type="button"
        phx-click="toggle_twitch_markers"
        class={[
          "relative inline-flex h-6 w-11 flex-shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors",
          if(@twitch_markers, do: "bg-purple-600", else: "bg-gray-700")
        ]}
      >
        <span class={[
          "pointer-events-none inline-block h-5 w-5 transform rounded-full bg-white shadow ring-0 transition duration-200 ease-in-out",
          if(@twitch_markers, do: "translate-x-5", else: "translate-x-0")
        ]} />
      </button>
      <div class="flex-1">
        <label class="text-sm font-medium text-gray-200 cursor-pointer">
          {gettext("Twitch markers")}
        </label>
        <p class="text-xs text-gray-400 mt-0.5">
          {gettext(
            "Add a stream marker at each track change to find them later in your VOD. Requires a live stream with VODs enabled."
          )}
        </p>
      </div>
    </div>
    """
  end

  @doc "Renders the degraded-mode toggle disabling Spotify play/pause/next/previous commands"
  attr :spotify_commands_disabled, :boolean, required: true

  @spec spotify_commands_disabled_toggle(map()) :: Phoenix.LiveView.Rendered.t()
  def spotify_commands_disabled_toggle(assigns) do
    ~H"""
    <div class="flex items-center space-x-3 px-4 py-3 bg-gray-900/50 rounded-lg border border-amber-700/50">
      <button
        type="button"
        phx-click="toggle_spotify_commands_disabled"
        class={[
          "relative inline-flex h-6 w-11 flex-shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors",
          if(@spotify_commands_disabled, do: "bg-amber-600", else: "bg-gray-700")
        ]}
      >
        <span class={[
          "pointer-events-none inline-block h-5 w-5 transform rounded-full bg-white shadow ring-0 transition duration-200 ease-in-out",
          if(@spotify_commands_disabled, do: "translate-x-5", else: "translate-x-0")
        ]} />
      </button>
      <div class="flex-1">
        <label class="text-sm font-medium text-gray-200 cursor-pointer">
          {gettext("Degraded mode (no Spotify control)")}
        </label>
        <p class="text-xs text-gray-400 mt-0.5">
          {gettext(
            "Don't send play/pause/next/previous commands to Spotify. Use if Spotify refuses to obey playback commands during your session."
          )}
        </p>
      </div>
    </div>
    """
  end

  @doc "Renders the interlude skip toggle with optional duration input"
  attr :interlude_skip, :boolean, required: true
  attr :interlude_threshold_s, :integer, required: true
  attr :tracks, :list, default: nil, doc: "Album tracks, used to preview how many tracks the threshold affects"

  @spec interlude_toggle(map()) :: Phoenix.LiveView.Rendered.t()
  def interlude_toggle(assigns) do
    assigns = assign(assigns, :skipped_count, skipped_count(assigns))

    ~H"""
    <form
      id="interlude-form"
      phx-change="set_interlude"
      class="flex items-center space-x-3 px-4 py-3 bg-gray-900/50 rounded-lg border border-gray-700"
    >
      <button
        type="button"
        phx-click={JS.dispatch("click", to: "#interlude-checkbox")}
        class={[
          "relative inline-flex h-6 w-11 flex-shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors",
          if(@interlude_skip, do: "bg-purple-600", else: "bg-gray-700")
        ]}
      >
        <span class={[
          "pointer-events-none inline-block h-5 w-5 transform rounded-full bg-white shadow ring-0 transition duration-200 ease-in-out",
          if(@interlude_skip, do: "translate-x-5", else: "translate-x-0")
        ]} />
      </button>
      <input id="interlude-checkbox" type="checkbox" name="enabled" checked={@interlude_skip} class="hidden" />
      <div class="flex-1">
        <label class="text-sm font-medium text-gray-200">{gettext("Skip interludes")}</label>
        <p class="text-xs text-gray-400 mt-0.5">{gettext("Skip voting for tracks shorter than the specified duration")}</p>
        <p :if={@skipped_count} class={["text-xs text-purple-300 mt-1", !@interlude_skip && "invisible"]}>
          {ngettext("%{count} track will not be voted on", "%{count} tracks will not be voted on", @skipped_count)}
        </p>
      </div>
      <div class={[
        "flex items-center space-x-2 transition-opacity",
        if(@interlude_skip, do: "opacity-100", else: "opacity-0 pointer-events-none")
      ]}>
        <input
          type="number"
          min="1"
          max="300"
          value={@interlude_threshold_s}
          name="threshold"
          class="w-16 bg-gray-800 border border-gray-600 rounded px-2 py-1 text-sm text-white text-center focus:outline-none focus:border-purple-500"
        />
        <span class="text-xs text-gray-400">{gettext("seconds")}</span>
      </div>
    </form>
    """
  end

  # Number of tracks shorter than the threshold (same rule as the session worker), nil without tracks.
  # Computed even when skip is off so the line keeps its height (hidden with `invisible`) and the box does not jump.
  defp skipped_count(%{tracks: tracks, interlude_threshold_s: s}) when is_list(tracks) do
    Enum.count(tracks, &interlude?(&1, true, s))
  end

  defp skipped_count(_), do: nil

  defp interlude?(track, true, threshold_s), do: (track.duration_ms || 0) < threshold_s * 1000
  defp interlude?(_track, _skip, _threshold_s), do: false

  @doc "Renders the submitter name toggle with optional name input, for track sessions."
  attr :submitter_enabled, :boolean, required: true
  attr :track_submitter, :string, required: true

  @spec submitter_toggle(map()) :: Phoenix.LiveView.Rendered.t()
  def submitter_toggle(assigns) do
    ~H"""
    <form phx-change="set_submitter" class="flex items-center space-x-3 px-4 py-3 bg-gray-900/50 rounded-lg border border-gray-700">
      <button
        type="button"
        phx-click={JS.dispatch("click", to: "#submitter-checkbox")}
        class={[
          "relative inline-flex h-6 w-11 flex-shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors",
          if(@submitter_enabled, do: "bg-purple-600", else: "bg-gray-700")
        ]}
      >
        <span class={[
          "pointer-events-none inline-block h-5 w-5 transform rounded-full bg-white shadow ring-0 transition duration-200 ease-in-out",
          if(@submitter_enabled, do: "translate-x-5", else: "translate-x-0")
        ]} />
      </button>
      <input id="submitter-checkbox" type="checkbox" name="enabled" checked={@submitter_enabled} class="hidden" />
      <div class="flex-1">
        <label class="text-sm font-medium text-gray-200">{gettext("Submitted by")}</label>
        <p class="text-xs text-gray-400 mt-0.5">{gettext("Credit who suggested this track")}</p>
      </div>
      <div class={[
        "transition-opacity",
        if(@submitter_enabled, do: "opacity-100", else: "opacity-0 pointer-events-none")
      ]}>
        <input
          type="text"
          name="submitter"
          value={@track_submitter}
          placeholder={gettext("Name")}
          phx-debounce="300"
          class="w-40 bg-gray-800 border border-gray-600 rounded px-2 py-1 text-sm text-white focus:outline-none focus:border-purple-500"
        />
      </div>
    </form>
    """
  end
end
