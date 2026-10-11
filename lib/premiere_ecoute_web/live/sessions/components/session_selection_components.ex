defmodule PremiereEcouteWeb.Sessions.Components.SessionSelectionComponents do
  @moduledoc """
  Components for the session selection/creation flow.

  Provides step-by-step UI components for configuring a new listening session:
  source buttons, content selection (album/playlist/track/free), vote options,
  and the backlog to choose an album from.
  """

  use PremiereEcouteWeb, :html

  import PremiereEcouteWeb.Sessions.Components.BacklogComponents

  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcouteWeb.Sessions.Components.EntryMatchComponent

  # ---------------------------------------------------------------------------
  # What is chosen in a step
  # ---------------------------------------------------------------------------

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  attr :cover, :string, default: nil
  attr :facts, :list, default: []
  slot :inner_block

  defp chosen(assigns) do
    ~H"""
    <.board_list class="mt-4">
      <.board_row id={@id} title={@title} subtitle={@subtitle} cover={@cover}>
        <:fact>
          <span :for={fact <- @facts} class="board-soft">{fact}</span>
        </:fact>
        {render_slot(@inner_block)}
      </.board_row>
    </.board_list>
    """
  end

  attr :search, :any, required: true, doc: "the async result of the search"
  attr :label, :string, required: true, doc: "shown while it loads"
  slot :inner_block, required: true

  defp results(assigns) do
    ~H"""
    <div :if={@search.loading} class="board-drop flex items-center justify-center gap-3 p-4">
      <.loading_spinner size="sm" />{@label}
    </div>
    <div :if={@search.ok? && @search.result != []} class="board-drop">
      <%= for item <- @search.result do %>
        {render_slot(@inner_block, item)}
      <% end %>
    </div>
    """
  end

  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  attr :cover, :string, default: nil
  attr :fact, :string, default: nil
  attr :rest, :global

  defp result(assigns) do
    ~H"""
    <button type="button" class="board-drop-item" {@rest}>
      <.cover src={@cover} class="w-12 h-12 object-cover shrink-0" />
      <span class="min-w-0 flex-1">
        <b class="block truncate">{@title}</b>
        <span class="block truncate board-soft">{@subtitle}</span>
      </span>
      <span :if={@fact} class="board-soft">{@fact}</span>
    </button>
    """
  end

  # ---------------------------------------------------------------------------
  # Step 1: Source selection buttons
  # ---------------------------------------------------------------------------

  @doc "Renders the source selection buttons with feature-flag-based disabling."
  attr :source_type, :string, default: nil
  attr :current_scope, :map, required: true

  @spec source_buttons(map()) :: Phoenix.LiveView.Rendered.t()
  def source_buttons(assigns) do
    assigns = assign(assigns, :sources, sources())

    ~H"""
    <div class="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-5 gap-3">
      <button
        :for={source <- @sources}
        type="button"
        class="board-option"
        aria-pressed={to_string(@source_type == source.id)}
        phx-click="select_source"
        phx-value-source={source.id}
        disabled={!PremiereEcouteCore.FeatureFlag.enabled?(source.flag, for: @current_scope.user)}
      >
        <b>{source.title}</b>
        <span class="board-soft">{source.from}</span>
      </button>
    </div>
    """
  end

  defp sources do
    [
      %{id: "album", flag: :listening_session_album, title: gettext("Album"), from: gettext("From Spotify")},
      %{id: "playlist", flag: :listening_session_playlist, title: gettext("Playlist"), from: gettext("From Spotify")},
      %{id: "track", flag: :listening_session_single, title: gettext("Track"), from: gettext("From Spotify")},
      %{id: "free", flag: :listening_session_free, title: gettext("Free"), from: gettext("From Spotify")},
      %{id: "clip", flag: :listening_session_clip, title: gettext("Clip"), from: gettext("From YouTube")}
    ]
  end

  # ---------------------------------------------------------------------------
  # Step 2A: Album selection
  # ---------------------------------------------------------------------------

  @doc "Renders the album search input, results dropdown, and selected album info card."
  attr :selected_album, :any, required: true
  attr :search_albums, :any, required: true
  attr :search_form, :any, required: true
  attr :backlog?, :boolean, required: true, doc: "whether an album can come from the backlog"
  attr :pick_to_match, :any, default: nil, doc: "the chosen entry, when its album is not known yet"
  attr :interlude_skip, :boolean, default: false
  attr :interlude_threshold_s, :integer, default: 45

  @spec album_step(map()) :: Phoenix.LiveView.Rendered.t()
  def album_step(assigns) do
    ~H"""
    <.board_step number={2} title={gettext("Album Selection")}>
      <div :if={@pick_to_match} class="board board-panel mb-5">
        <p class="font-bold">{pick_title(@pick_to_match)} <span class="board-soft">{pick_subtitle(@pick_to_match)}</span></p>
        <.live_component module={EntryMatchComponent} id={"match-#{@pick_to_match.id}"} pick={@pick_to_match} />
      </div>
      <div class="board-bar mb-0">
        <div class="relative flex-1" phx-hook="ClickOutside" id="search-container" data-event="clear_search_results">
          <.form
            for={@search_form}
            id="album-search-form"
            phx-change="search_albums"
            phx-submit="search_albums"
            class="board-search h-full"
          >
            <.icon name="hero-magnifying-glass" class="w-5 h-5" />
            <input
              type="text"
              id={@search_form[:query].id}
              name={@search_form[:query].name}
              value={@search_form[:query].value}
              placeholder={gettext("Search Spotify albums...")}
              autocomplete="off"
              phx-debounce="300"
            />
          </.form>

          <.results :let={album} search={@search_albums} label={gettext("Searching albums...")}>
            <.result
              title={album.name}
              subtitle={to_string(album.artist)}
              cover={album.cover_url}
              fact={album.release_date && to_string(album.release_date.year)}
              phx-click="select_album"
              phx-value-album_id={Map.get(album.provider_ids, :spotify)}
            />
          </.results>
        </div>
        <button :if={@backlog?} type="button" phx-click="open_backlog" class="board-choice">{gettext("Backlog")}</button>
      </div>

      <.chosen
        :if={@selected_album.ok? && @selected_album.result}
        id="selected-album"
        title={@selected_album.result.name}
        subtitle={to_string(@selected_album.result.artist)}
        cover={@selected_album.result.cover_url}
        facts={album_facts(@selected_album.result)}
      >
        <ol class="board-line max-h-72 overflow-y-auto py-2">
          <%= for {track, index} <- Enum.with_index(@selected_album.result.tracks, 1) do %>
            <% skipped = interlude?(track, @interlude_skip, @interlude_threshold_s) %>
            <li class={["flex items-center gap-3 py-1.5 pr-3", skipped && "opacity-50"]}>
              <span class="board-soft w-7 text-right tabular-nums">{index}</span>
              <span class="flex-1 min-w-0 truncate">{track.name}</span>
              <span :if={skipped} class="board-label">{gettext("no vote")}</span>
              <span class="board-soft tabular-nums">{PremiereEcouteCore.Duration.timer(track.duration_ms)}</span>
            </li>
          <% end %>
        </ol>
      </.chosen>
    </.board_step>
    """
  end

  attr :pick, :any, required: true

  defp pick_cover(assigns) do
    ~H"""
    <button
      id={"choose-#{@pick.id}"}
      type="button"
      class="pick-cover"
      phx-click="choose_pick"
      phx-value-id={@pick.id}
    >
      <span class="board-cover">
        <.pixel_icon name="sessions" class="w-9 h-9" />
        <.cover :if={@pick.cover_url} src={@pick.cover_url} />
      </span>
      <b>{pick_title(@pick)}</b>
      <span class="board-soft">{pick_subtitle(@pick)}</span>
    </button>
    """
  end

  defp album_facts(album) do
    minutes = album.tracks |> Enum.sum_by(&(&1.duration_ms || 0)) |> div(60_000)
    year = if album.release_date, do: to_string(album.release_date.year), else: gettext("Unknown")

    ["#{album.total_tracks} #{gettext("tracks")}", "#{minutes} #{gettext("min")}", year]
  end

  # ---------------------------------------------------------------------------
  # Backlog modal
  # ---------------------------------------------------------------------------

  @doc "Renders the backlog to choose an album from: the plan of the day, then the rest, or one at random."
  attr :planned_today, :list, required: true, doc: "entries planned today"
  attr :backlog, :list, required: true, doc: "the other entries that can be listened to"
  attr :empty, :boolean, required: true, doc: "whether there is nothing to choose from, whatever is searched"
  attr :query, :string, required: true
  attr :pick_spinning, :boolean, required: true
  attr :random_pick, :any, default: nil

  @spec backlog_modal(map()) :: Phoenix.LiveView.Rendered.t()
  def backlog_modal(assigns) do
    ~H"""
    <.modal id="backlog-modal" show on_cancel="close_backlog" size="xl">
      <:header>{gettext("Backlog")}</:header>

      <.empty_state
        :if={@empty}
        title={gettext("Your backlog is empty")}
        description={gettext("Keep the albums you want to listen to with your chat, even those that are not released yet.")}
        palette="sky"
        size="sm"
      />

      <.board_bar :if={!@empty} class="mb-5">
        <form id="backlog-search" phx-change="search_backlog" phx-submit="search_backlog" class="flex flex-1">
          <label class="board-search">
            <.icon name="hero-magnifying-glass" class="w-5 h-5" />
            <input
              type="text"
              name="query"
              value={@query}
              placeholder={gettext("Search your backlog...")}
              aria-label={gettext("Search your backlog...")}
              autocomplete="off"
              phx-debounce="150"
            />
          </label>
        </form>
        <button type="button" phx-click="spin_wheel" class="board-choice" disabled={@pick_spinning}>{gettext("Random")}</button>
      </.board_bar>

      <div :if={@pick_spinning} class="board board-panel mb-5 flex items-center gap-3">
        <.loading_spinner size="sm" />{gettext("Spinning...")}
      </div>
      <.board_list :if={@random_pick} palette="sky" class="mb-5">
        <.board_row
          id="random-pick"
          title={pick_title(@random_pick)}
          subtitle={pick_subtitle(@random_pick)}
          cover={@random_pick.cover_url}
        >
          <:fact :if={suggested_by(@random_pick)}><span class="board-soft">{suggested_by(@random_pick)}</span></:fact>
          <:tool>
            <.button type="button" phx-click="choose_pick" phx-value-id={@random_pick.id} variant="primary">
              {gettext("Use this album")}
            </.button>
          </:tool>
        </.board_row>
      </.board_list>

      <div class="max-h-[55vh] overflow-y-auto">
        <section :if={@planned_today != []} id="today-plan" class="mb-5">
          <h3 class="board-title board-title-small">{gettext("Today's plan")}</h3>
          <div class="pick-wall pick-wall-large"><.pick_cover :for={pick <- @planned_today} pick={pick} /></div>
        </section>
        <section :if={@backlog != []} id="from-backlog">
          <h3 class="board-title board-title-small">{gettext("Ready to play")}</h3>
          <div class="pick-wall"><.pick_cover :for={pick <- @backlog} pick={pick} /></div>
        </section>
        <p :if={!@empty && @planned_today == [] && @backlog == []}>{gettext("No album matches.")}</p>
      </div>

      <:footer>
        <.button navigate={~p"/sessions/backlog"} variant="ghost">{gettext("Manage the backlog")}</.button>
      </:footer>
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
    <.board_step number={2} title={gettext("Playlist Selection")}>
      <div :if={@user_playlists.loading} class="flex items-center gap-3 py-4">
        <.loading_spinner size="sm" />{gettext("Loading your playlists...")}
      </div>

      <form :if={@user_playlists.ok? && @user_playlists.result != []} phx-change="select_playlist" class="board-bar mb-0">
        <select name="playlist_id" class="board-select flex-1" aria-label={gettext("Choose a playlist...")}>
          <option value="" disabled selected>{gettext("Choose a playlist...")}</option>
          <option :for={playlist <- @user_playlists.result} value={playlist.playlist_id}>
            {playlist.title} - {String.capitalize(to_string(playlist.provider))}
          </option>
        </select>
      </form>

      <.chosen
        :if={@selected_playlist.ok? && @selected_playlist.result}
        id="selected-playlist"
        title={@selected_playlist.result.title}
        subtitle={"#{String.capitalize(to_string(@selected_playlist.result.provider))} #{gettext("playlist")}"}
        cover={@selected_playlist.result.cover_url}
        facts={
          if (@selected_playlist.result.track_count || 0) > 0,
            do: ["#{@selected_playlist.result.track_count} #{gettext("tracks")}"],
            else: []
        }
      />
    </.board_step>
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
    <.board_step number={2} title={gettext("Track Selection")}>
      <div class="board-bar mb-0">
        <div class="relative flex-1" phx-hook="ClickOutside" id="track-search-container" data-event="clear_search_results">
          <.form
            for={@search_form}
            id="track-search-form"
            phx-change="search_tracks"
            phx-submit="search_tracks"
            class="board-search h-full"
          >
            <.icon name="hero-magnifying-glass" class="w-5 h-5" />
            <input
              type="text"
              id={@search_form[:query].id}
              name={@search_form[:query].name}
              value={@search_form[:query].value}
              placeholder={gettext("Search Spotify tracks...")}
              autocomplete="off"
              phx-debounce="300"
            />
          </.form>

          <.results :let={track} search={@search_tracks} label={gettext("Searching tracks...")}>
            <.result
              title={track.name}
              subtitle={to_string(track.artist)}
              cover={track.cover_url}
              fact={PremiereEcouteCore.Duration.timer(track.duration_ms)}
              phx-click="select_track"
              phx-value-track_id={Map.get(track.provider_ids, :spotify)}
            />
          </.results>
        </div>
        <button type="button" phx-click="fetch_currently_playing" class="board-choice" title={gettext("Use currently playing")}>
          {gettext("Currently playing")}
        </button>
      </div>

      <.chosen
        :if={@selected_track.ok? && @selected_track.result}
        id="selected-track"
        title={@selected_track.result.name}
        subtitle={to_string(@selected_track.result.artist)}
        cover={@selected_track.result.cover_url}
        facts={[PremiereEcouteCore.Duration.timer(@selected_track.result.duration_ms)]}
      />
    </.board_step>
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
    <.board_step number={2} title={gettext("Clip Selection")}>
      <div class="board-bar mb-0">
        <div class="relative flex-1" phx-hook="ClickOutside" id="clip-search-container" data-event="clear_search_results">
          <.form
            for={@clip_search_form}
            id="clip-search-form"
            phx-change="search_clip_videos"
            phx-submit="search_clip_videos"
            class="board-search h-full"
          >
            <.icon name="hero-magnifying-glass" class="w-5 h-5" />
            <input
              type="text"
              id={@clip_search_form[:query].id}
              name={@clip_search_form[:query].name}
              value={@clip_search_form[:query].value}
              placeholder={gettext("Search YouTube videos...")}
              autocomplete="off"
              phx-debounce="300"
            />
          </.form>

          <.results :let={video} search={@search_clip_videos} label={gettext("Searching videos...")}>
            <button type="button" class="board-drop-item" phx-click="select_clip_video" phx-value-video_id={video.id}>
              <img :if={video.thumbnail_url} src={video.thumbnail_url} alt="" class="w-20 h-12 object-cover shrink-0" />
              <span class="min-w-0">
                <b class="block truncate">{video.title}</b>
                <span class="block truncate board-soft">{video.channel_title}</span>
              </span>
            </button>
          </.results>
        </div>
      </div>

      <%= if @selected_clip_video.ok? && @selected_clip_video.result do %>
        <div id="selected-clip-video" class="board board-panel mt-4 flex items-center gap-5">
          <img
            :if={@selected_clip_video.result.thumbnail_url}
            src={@selected_clip_video.result.thumbnail_url}
            alt={@selected_clip_video.result.title}
            class="w-40 aspect-video object-cover shrink-0"
          />
          <div class="min-w-0">
            <h3 class="board-title mb-0">{@selected_clip_video.result.title}</h3>
            <p class="board-soft">{@selected_clip_video.result.channel_title}</p>
          </div>
        </div>

        <div class="mt-3" id="resolved-clip-single">
          <div :if={@resolved_clip_single.loading} class="flex items-center gap-3">
            <.loading_spinner size="sm" />{gettext("Checking this video against Spotify...")}
          </div>

          <.board_list :if={@resolved_clip_single.ok? && @resolved_clip_single.result}>
            <.board_row
              id="matched-single"
              title={@resolved_clip_single.result.name}
              subtitle={@resolved_clip_single.result.artist && @resolved_clip_single.result.artist.name}
              cover={@resolved_clip_single.result.cover_url}
            >
              <:fact>
                <.status_badge variant="success">{gettext("Matched on Spotify")}</.status_badge>
              </:fact>
            </.board_row>
          </.board_list>

          <div :if={@resolved_clip_single.failed} class="board board-panel">
            <.status_badge variant="warning">{gettext("No Spotify match. Try another video.")}</.status_badge>
          </div>
        </div>
      <% end %>
    </.board_step>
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
    <.board_step number={2} title={gettext("Session Name")}>
      <form phx-change="update_free_session_name" class="board-bar mb-0">
        <label class="board-search">
          <input
            type="text"
            name="name"
            value={@free_session_name}
            placeholder={gettext("Session name")}
            phx-debounce="300"
          />
        </label>
      </form>
    </.board_step>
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
    assigns = assign(assigns, :options, vote_options(assigns.vote_options_preset))

    ~H"""
    <.board_step number={3} title={gettext("Options")}>
      <div class="board-bar mb-0">
        <form id="vote-options-preset-form" phx-change="vote_options_preset_change" class="flex">
          <select name="preset" class="board-select w-full" aria-label={gettext("Choose vote format...")}>
            <option value="" disabled={@vote_options_preset != nil} selected={@vote_options_preset == nil}>
              {gettext("Choose vote format...")}
            </option>
            <option value="0-10" selected={@vote_options_preset == "0-10"}>{gettext("0-10 Rating")}</option>
            <option value="1-5" selected={@vote_options_preset == "1-5"}>{gettext("1-5 Rating")}</option>
            <option value="67" selected={@vote_options_preset == "67"}>{"Six seveeeen!"}</option>
            <option value="smash-pass" selected={@vote_options_preset == "smash-pass"}>{"Smash or Pass"}</option>
          </select>
        </form>

        <div class="flex flex-1 flex-wrap items-center gap-x-4 px-5 py-2 font-bold">
          <span :for={option <- @options}>{option}</span>
          <span :if={@options == []} class="board-soft font-normal">{gettext("Select a format to see options")}</span>
        </div>
      </div>

      <%= if @source_type == "free" && @options != [] do %>
        <% poll_allowed = length(@options) <= 5 %>
        <div class="grid grid-cols-2 gap-3 mt-3">
          <button
            type="button"
            class="board-option"
            aria-pressed={to_string(@free_vote_mode == "chat")}
            phx-click="select_free_vote_mode"
            phx-value-mode="chat"
          >
            <b>{gettext("Chat")}</b>
          </button>
          <button
            type="button"
            class="board-option"
            aria-pressed={to_string(@free_vote_mode == "poll")}
            phx-click="select_free_vote_mode"
            phx-value-mode="poll"
            disabled={!poll_allowed}
          >
            <b>{gettext("Twitch Poll")}</b>
            <span :if={!poll_allowed} class="board-soft">{gettext("(≤ 5 options only)")}</span>
          </button>
        </div>
      <% end %>
    </.board_step>
    """
  end

  defp vote_options(preset) when preset in [nil, ""], do: []
  defp vote_options(preset), do: ListeningSession.vote_options(preset)

  # ---------------------------------------------------------------------------
  # Settings of the session
  # ---------------------------------------------------------------------------

  @doc "Renders the autostart toggle option"
  attr :autostart, :boolean, required: true

  @spec autostart_toggle(map()) :: Phoenix.LiveView.Rendered.t()
  def autostart_toggle(assigns) do
    ~H"""
    <.board_setting
      title={gettext("Auto-start first track")}
      description={gettext("Automatically play the first track 1 second after session starts")}
    >
      <.board_switch checked={@autostart} label={gettext("Auto-start first track")} phx-click="toggle_autostart" />
    </.board_setting>
    """
  end

  @doc "Renders the album vote toggle: viewers cast a single vote for the whole album instead of one per track"
  attr :album_vote, :boolean, required: true

  @spec album_vote_toggle(map()) :: Phoenix.LiveView.Rendered.t()
  def album_vote_toggle(assigns) do
    ~H"""
    <.board_setting
      title={gettext("Vote for the whole album")}
      description={
        gettext(
          "Viewers cast a single vote for the album, open during the whole session, instead of one vote per track. Their first vote counts."
        )
      }
    >
      <.board_switch checked={@album_vote} label={gettext("Vote for the whole album")} phx-click="toggle_album_vote" />
    </.board_setting>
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
    <.board_setting
      title={gettext("Degraded mode (no Spotify control)")}
      description={
        gettext(
          "Don't send play/pause/next/previous commands to Spotify. Use if Spotify refuses to obey playback commands during your session."
        )
      }
    >
      <.board_switch
        checked={@spotify_commands_disabled}
        label={gettext("Degraded mode (no Spotify control)")}
        phx-click="toggle_spotify_commands_disabled"
      />
    </.board_setting>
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
    <form id="interlude-form" phx-change="set_interlude" class="board-setting board-setting-wide">
      <div class="min-w-0">
        <b class="block">{gettext("Skip interludes")}</b>
        <span class="board-soft">{gettext("Skip voting for tracks shorter than the specified duration")}</span>
        <p :if={@skipped_count} class={["text-purple-300", !@interlude_skip && "invisible"]}>
          {ngettext("%{count} track will not be voted on", "%{count} tracks will not be voted on", @skipped_count)}
        </p>
      </div>
      <div class="flex shrink-0 items-center gap-4">
        <label class={["flex items-center gap-2", !@interlude_skip && "invisible"]}>
          <input
            type="number"
            min="1"
            max="300"
            value={@interlude_threshold_s}
            name="threshold"
            class="w-16 px-2 py-1 text-center"
          />
          {gettext("seconds")}
        </label>
        <.board_switch name="enabled" checked={@interlude_skip} label={gettext("Skip interludes")} />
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
    <form phx-change="set_submitter" class="board-setting board-setting-wide">
      <div class="min-w-0">
        <b class="block">{gettext("Submitted by")}</b>
        <span class="board-soft">{gettext("Credit who suggested this track")}</span>
      </div>
      <div class="flex shrink-0 items-center gap-4">
        <input
          type="text"
          name="submitter"
          value={@track_submitter}
          placeholder={gettext("Name")}
          phx-debounce="300"
          class={["w-40 px-2 py-1", !@submitter_enabled && "invisible"]}
        />
        <.board_switch name="enabled" checked={@submitter_enabled} label={gettext("Submitted by")} />
      </div>
    </form>
    """
  end
end
