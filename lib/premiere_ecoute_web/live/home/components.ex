defmodule PremiereEcouteWeb.Home.Components do
  @moduledoc """
  Components specific to the HomeLive page.

  Provides album squares, radio track cards, session rows, and the scroll carousel wrapper.
  """

  use Phoenix.Component
  use Gettext, backend: PremiereEcoute.Gettext

  use PremiereEcouteWeb, :verified_routes

  import PremiereEcouteWeb.Components.Images
  import PremiereEcouteWeb.ReturnTo, only: [session_href: 3]

  alias PremiereEcoute.Sessions.ListeningSession

  @doc """
  Highlights the Wrapped of the current user once it is ready, and next to it, for a streamer, the year of their Premières Écoutes. Renders nothing without any of them.
  """
  attr(:recap, :any, default: nil, doc: "the available `Wrapped.Recap`, if any")
  attr(:streamer, :any, default: nil, doc: "the streamer whose year is linked")
  attr(:streamer_year, :integer, default: nil, doc: "the year of the streamer to link, if any")

  @spec wrapped_banner(map()) :: Phoenix.LiveView.Rendered.t()
  def wrapped_banner(assigns) do
    assigns = assign(assigns, :both, assigns.recap != nil and assigns.streamer_year != nil)

    ~H"""
    <div :if={@recap || @streamer_year} class={["mb-8 grid gap-4", @both && "lg:grid-cols-2"]}>
      <.wrapped_link
        :if={@recap}
        id="wrapped-banner"
        navigate={~p"/wrapped/#{@recap.year}"}
        icon="hero-sparkles"
        title={gettext("Wrapped %{year}", year: @recap.year)}
        subtitle={gettext("Your year in music is ready")}
        half={@both}
      />
      <.wrapped_link
        :if={@streamer_year}
        id="wrapped-streamer-banner"
        navigate={~p"/wrapped/#{@streamer_year}/streamers/#{@streamer.username}"}
        icon="hero-microphone"
        title={gettext("Premières Écoutes %{year}", year: @streamer_year)}
        subtitle={gettext("Your year as a streamer is ready")}
        half={@both}
      />
    </div>
    """
  end

  attr(:id, :string, required: true)
  attr(:navigate, :string, required: true)
  attr(:icon, :string, required: true)
  attr(:title, :string, required: true)
  attr(:subtitle, :string, required: true)
  attr(:half, :boolean, required: true, doc: "shares the row: the subtitle goes below the title")

  defp wrapped_link(assigns) do
    ~H"""
    <.link
      id={@id}
      navigate={@navigate}
      class={[
        "group relative isolate flex min-h-36 items-center justify-between gap-4 overflow-hidden rounded-xl py-10 text-white shadow-lg shadow-purple-900/20 ring-1 ring-white/20",
        if(@half, do: "px-5 sm:px-8", else: "px-8")
      ]}
      style="background: linear-gradient(to right, #4a22b0, #93184f);"
    >
      <%!-- Veils of light folding over plum, behind the text (LightVeils hook) --%>
      <canvas
        id={"#{@id}-veils"}
        phx-hook="LightVeils"
        phx-update="ignore"
        aria-hidden="true"
        class="absolute inset-0 -z-10 h-full w-full"
      ></canvas>
      <div class="flex items-center gap-4 min-w-0 [text-shadow:0_1px_12px_rgb(30_8_50/0.6)]">
        <PremiereEcouteWeb.CoreComponents.icon name={@icon} class="w-9 h-9 flex-shrink-0" />
        <p :if={!@half} class="truncate text-2xl sm:text-4xl">
          <span class="font-extrabold">{@title}</span>
          <span class="text-white/85">· {@subtitle}</span>
        </p>
        <p :if={@half} class="min-w-0">
          <span class="block text-xl sm:text-3xl font-extrabold">{@title}</span>
          <span class="block text-sm sm:text-lg text-white/85">{@subtitle}</span>
        </p>
      </div>
      <PremiereEcouteWeb.CoreComponents.icon
        name="hero-arrow-right"
        class="w-9 h-9 flex-shrink-0 transition-transform group-hover:translate-x-1"
      />
    </.link>
    """
  end

  @doc """
  Renders a scrollable carousel with prev/next round buttons driven by the ScrollCarousel hook.

  ## Slots

    * `:items` – the carousel items

  ## Examples

      <.scroll_carousel id="album-carousel">
        <div class="flex-shrink-0 w-36 h-36">...</div>
      </.scroll_carousel>
  """
  attr(:id, :string, required: true)
  slot(:inner_block, required: true)

  @spec scroll_carousel(map()) :: Phoenix.LiveView.Rendered.t()
  def scroll_carousel(assigns) do
    ~H"""
    <div class="relative" id={@id} phx-hook="ScrollCarousel">
      <button
        data-carousel-prev
        class="absolute -left-4 top-1/2 -translate-y-1/2 z-10 w-8 h-8 rounded-full bg-white/40 hover:bg-white/55 border border-white/40 flex items-center justify-center transition-all opacity-0 pointer-events-none"
      >
        <svg class="w-4 h-4 text-white" fill="none" stroke="currentColor" viewBox="0 0 24 24">
          <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M15 19l-7-7 7-7" />
        </svg>
      </button>

      <div data-carousel-track class="flex gap-4 overflow-x-hidden scroll-smooth">
        {render_slot(@inner_block)}
      </div>

      <button
        data-carousel-next
        class="absolute -right-4 top-1/2 -translate-y-1/2 z-10 w-8 h-8 rounded-full bg-white/40 hover:bg-white/55 border border-white/40 flex items-center justify-center transition-all"
      >
        <svg class="w-4 h-4 text-white" fill="none" stroke="currentColor" viewBox="0 0 24 24">
          <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 5l7 7-7 7" />
        </svg>
      </button>
    </div>
    """
  end

  @doc """
  Renders a square album card with a cover image and a hover overlay showing name and artist.

  Optionally accepts `href` to make the card a clickable link.
  """
  attr(:album, :map, required: true)
  attr(:href, :string, default: nil)

  @spec album_square(map()) :: Phoenix.LiveView.Rendered.t()
  def album_square(assigns) do
    ~H"""
    <.link href={@href} class="relative group flex-shrink-0 w-36 h-36 rounded-lg overflow-hidden shadow-lg block">
      <%= if @album.cover_url do %>
        <.cover src={@album.cover_url} alt={@album.name} class="w-full h-full object-cover" />
      <% else %>
        <div class="w-full h-full bg-gradient-to-br from-indigo-900 to-purple-900 flex items-center justify-center">
          <svg class="w-10 h-10 text-white/40" fill="currentColor" viewBox="0 0 20 20">
            <path d="M18 3a1 1 0 00-1.196-.98L3 6.687a1 1 0 000 1.838l4.49 1.497L9.5 14.75a1 1 0 001.838 0L15.014 10H18a1 1 0 001-1V4a1 1 0 00-1-1z" />
          </svg>
        </div>
      <% end %>
      <div class="absolute inset-0 bg-black/70 opacity-0 group-hover:opacity-100 transition-opacity duration-200 flex flex-col justify-end p-2">
        <p class="text-white text-xs font-semibold leading-tight truncate">{@album.name}</p>
        <p class="text-slate-300 text-xs truncate">{@album.artist}</p>
      </div>
    </.link>
    """
  end

  @doc """
  Renders a square album card with a hover overlay that includes an "Add to Wantlist" button.

  Accepts `session_id` to link to the session page. The wantlist button fires a
  `add_album_to_wantlist` event with the album_id. When `missed` is true, a small
  indicator is shown to flag a session the viewer didn't vote in.
  """
  attr(:session, :map, required: true)
  attr(:return_to, :string, default: nil)
  attr(:in_wantlist, :boolean, default: false)
  attr(:missed, :boolean, default: false)

  @spec album_square_wantlist(map()) :: Phoenix.LiveView.Rendered.t()
  def album_square_wantlist(assigns) do
    ~H"""
    <div class="relative group flex-shrink-0 w-36 h-36 rounded-lg overflow-hidden shadow-lg">
      <.link href={session_href(@session.user.username, @session.share_token, @return_to)} class="block w-full h-full">
        <%= if @session.album && @session.album.cover_url do %>
          <.cover src={@session.album.cover_url} alt={@session.album.name} class="w-full h-full object-cover" />
        <% else %>
          <div class="w-full h-full bg-gradient-to-br from-indigo-900 to-purple-900 flex items-center justify-center">
            <svg class="w-10 h-10 text-white/40" fill="currentColor" viewBox="0 0 20 20">
              <path d="M18 3a1 1 0 00-1.196-.98L3 6.687a1 1 0 000 1.838l4.49 1.497L9.5 14.75a1 1 0 001.838 0L15.014 10H18a1 1 0 001-1V4a1 1 0 00-1-1z" />
            </svg>
          </div>
        <% end %>
        <div class="absolute inset-0 bg-black/70 opacity-0 group-hover:opacity-100 transition-opacity duration-200 flex flex-col justify-end p-2">
          <p class="text-white text-xs font-semibold leading-tight truncate">{@session.album && @session.album.name}</p>
          <p class="text-slate-300 text-xs truncate">{@session.album && @session.album.artist}</p>
        </div>
      </.link>
      <%= if @missed do %>
        <span
          class="absolute top-2 left-2 w-2.5 h-2.5 rounded-full bg-pink-500 ring-2 ring-black/40"
          title={gettext("You didn't vote in this session")}
        ></span>
      <% end %>
      <%= if @session.album do %>
        <button
          phx-click="add_album_to_wantlist"
          phx-value-album-id={@session.album.id}
          data-cuelume-toggle="bloom"
          class={[
            "absolute top-2 right-2 w-7 h-7 rounded-full flex items-center justify-center transition-all",
            "opacity-0 group-hover:opacity-100",
            if(@in_wantlist,
              do: "bg-purple-600/90 text-white",
              else: "bg-black/60 hover:bg-purple-600/80 text-white"
            )
          ]}
          title={if @in_wantlist, do: "Already in wantlist", else: "Add to wantlist"}
        >
          <svg class="w-3.5 h-3.5" fill={if @in_wantlist, do: "currentColor", else: "none"} stroke="currentColor" viewBox="0 0 24 24">
            <path
              stroke-linecap="round"
              stroke-linejoin="round"
              stroke-width="2"
              d="M4.318 6.318a4.5 4.5 0 000 6.364L12 20.364l7.682-7.682a4.5 4.5 0 00-6.364-6.364L12 7.636l-1.318-1.318a4.5 4.5 0 00-6.364 0z"
            />
          </svg>
        </button>
      <% end %>
    </div>
    """
  end

  @doc """
  Renders a compact rectangular card for a radio track, showing name, artist, and time.
  """
  attr(:track, :map, required: true)

  @spec radio_track_card(map()) :: Phoenix.LiveView.Rendered.t()
  def radio_track_card(assigns) do
    ~H"""
    <div class="relative flex-shrink-0 w-36 h-10 rounded-lg overflow-hidden border border-white/10 shadow-lg bg-white/5 flex flex-col justify-center px-2">
      <p class="text-white text-xs font-semibold leading-tight truncate">{@track.name}</p>
      <p class="text-slate-400 text-xs truncate">{@track.artist} · {Calendar.strftime(@track.started_at, "%H:%M")}</p>
    </div>
    """
  end

  @doc """
  Renders a non-clickable upcoming session card as a square album cover with a status badge overlay.
  """
  attr(:session, :map, required: true)

  @spec upcoming_session_card(map()) :: Phoenix.LiveView.Rendered.t()
  def upcoming_session_card(assigns) do
    ~H"""
    <div class="relative group flex-shrink-0 w-36 h-36 rounded-lg overflow-hidden shadow-lg">
      <%= if @session.album && @session.album.cover_url do %>
        <.cover src={@session.album.cover_url} alt={ListeningSession.title(@session)} class="w-full h-full object-cover" />
      <% else %>
        <div class="w-full h-full bg-gradient-to-br from-indigo-900 to-purple-900 flex items-center justify-center">
          <svg class="w-10 h-10 text-white/40" fill="currentColor" viewBox="0 0 20 20">
            <path d="M18 3a1 1 0 00-1.196-.98L3 6.687a1 1 0 000 1.838l4.49 1.497L9.5 14.75a1 1 0 001.838 0L15.014 10H18a1 1 0 001-1V4a1 1 0 00-1-1z" />
          </svg>
        </div>
      <% end %>
      <div class="absolute inset-0 bg-black/70 opacity-0 group-hover:opacity-100 transition-opacity duration-200 flex flex-col justify-end p-2">
        <p class="text-white text-xs font-semibold leading-tight truncate">{ListeningSession.title(@session)}</p>
        <p class="text-slate-300 text-xs truncate">{ListeningSession.artist(@session)}</p>
      </div>
      <span class={[
        "absolute top-2 right-2 text-xs px-1.5 py-0.5 rounded font-medium",
        case @session.status do
          :active -> "bg-green-600/80 text-white"
          :preparing -> "bg-indigo-600/80 text-white"
        end
      ]}>
        {case @session.status do
          :active -> "Live"
          :preparing -> "Ready"
        end}
      </span>
    </div>
    """
  end

  @doc """
  Renders a single row in the upcoming sessions panel.
  Active sessions are highlighted with a green left border.
  """
  attr(:session, :map, required: true)

  @spec session_row(map()) :: Phoenix.LiveView.Rendered.t()
  def session_row(assigns) do
    ~H"""
    <.link href={~p"/sessions/#{@session.share_token}/dashboard"} class="group block">
      <div class={[
        "flex items-center gap-4 px-4 py-3 hover:bg-white/5 transition-all border-l-2",
        if(@session.status == :active, do: "border-l-green-500", else: "border-l-transparent")
      ]}>
        <div class="flex-shrink-0 w-12 h-12 rounded-lg overflow-hidden">
          <%= if @session.album && @session.album.cover_url do %>
            <img
              src={@session.album.cover_url}
              alt={ListeningSession.title(@session)}
              class="w-full h-full object-cover"
              loading="lazy"
            />
          <% else %>
            <div class="w-full h-full bg-gradient-to-br from-indigo-900 to-purple-900 flex items-center justify-center">
              <svg class="w-5 h-5 text-white/40" fill="currentColor" viewBox="0 0 20 20">
                <path d="M18 3a1 1 0 00-1.196-.98L3 6.687a1 1 0 000 1.838l4.49 1.497L9.5 14.75a1 1 0 001.838 0L15.014 10H18a1 1 0 001-1V4a1 1 0 00-1-1z" />
              </svg>
            </div>
          <% end %>
        </div>

        <div class="flex-1 min-w-0">
          <p class={[
            "text-sm font-semibold truncate",
            if(@session.status == :active, do: "text-white", else: "text-slate-300")
          ]}>
            {ListeningSession.title(@session)}
          </p>
          <p class="text-slate-400 text-xs truncate">{ListeningSession.artist(@session)}</p>
        </div>

        <span class={[
          "flex-shrink-0 text-xs px-2 py-1 rounded",
          case @session.status do
            :active -> "bg-green-600/20 text-green-400"
            :preparing -> "bg-indigo-600/20 text-indigo-400"
          end
        ]}>
          {case @session.status do
            :active -> "Live"
            :preparing -> "Ready"
          end}
        </span>

        <svg
          class="w-4 h-4 text-slate-600 group-hover:text-slate-400 transition-colors flex-shrink-0"
          fill="none"
          stroke="currentColor"
          viewBox="0 0 24 24"
        >
          <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 5l7 7-7 7" />
        </svg>
      </div>
    </.link>
    """
  end
end
