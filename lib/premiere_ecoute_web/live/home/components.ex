defmodule PremiereEcouteWeb.Home.Components do
  @moduledoc """
  Components specific to the HomeLive page.

  Provides the Wrapped banner, the first card, the past sessions and the dates of the cards.
  """

  use Phoenix.Component
  use Gettext, backend: PremiereEcoute.Gettext

  use PremiereEcouteWeb, :verified_routes

  import PremiereEcouteWeb.Components.PixelCard
  import PremiereEcouteWeb.Components.PixelIcon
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
    <div :if={@recap || @streamer_year} class={["mb-3.5 grid gap-3.5", @both && "lg:grid-cols-2"]}>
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
        "group relative isolate flex min-h-20 items-center justify-between gap-4 overflow-hidden py-4 text-white shadow-lg shadow-purple-900/20 ring-1 ring-white/20",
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
        <PremiereEcouteWeb.CoreComponents.icon name={@icon} class="w-7 h-7 flex-shrink-0" />
        <p :if={!@half} class="truncate text-xl sm:text-2xl">
          <span class="font-extrabold">{@title}</span>
          <span class="text-white/85">· {@subtitle}</span>
        </p>
        <p :if={@half} class="min-w-0">
          <span class="block text-lg sm:text-xl font-extrabold">{@title}</span>
          <span class="block text-sm sm:text-base text-white/85">{@subtitle}</span>
        </p>
      </div>
      <PremiereEcouteWeb.CoreComponents.icon
        name="hero-arrow-right"
        class="w-7 h-7 flex-shrink-0 transition-transform group-hover:translate-x-1"
      />
    </.link>
    """
  end

  @doc """
  Renders the first card of the page: a large picture, a title in lamps and a pink caption, over a strip for what comes next.
  """
  attr(:title, :string, required: true)
  attr(:session, :any, default: nil, doc: "the session whose cover is shown, waves are drawn without it")
  slot(:inner_block, required: true)
  slot(:strip, doc: "under the caption")

  @spec first_card(map()) :: Phoenix.LiveView.Rendered.t()
  def first_card(assigns) do
    ~H"""
    <.pixel_card
      id="home-first"
      title={@title}
      palette="plum"
      size="lg"
      src={@session && ListeningSession.cover_url(@session)}
      class="home-first"
    >
      <div class="home-caption">{render_slot(@inner_block)}</div>
      {render_slot(@strip)}
    </.pixel_card>
    """
  end

  @doc """
  Renders the heading of the first card: a title over two lines at most, a line under it and a score next to them.
  """
  attr(:title, :string, required: true)
  attr(:subtitle, :string, default: nil)
  attr(:score, :any, default: nil, doc: "nothing is shown unless it is a number")

  @spec first_heading(map()) :: Phoenix.LiveView.Rendered.t()
  def first_heading(assigns) do
    ~H"""
    <div class="flex items-start justify-between gap-4 mb-5">
      <div class="min-w-0">
        <h3 class="home-heading">{@title}</h3>
        <p :if={@subtitle not in [nil, ""]}>{@subtitle}</p>
      </div>
      <.pixel_text :if={is_number(@score)} id="home-first-score" text={decimal(@score)} cell={6} class="pt-1" />
    </div>
    """
  end

  @doc """
  Renders the past sessions as tubes, next to each other.
  """
  attr(:sessions, :list, required: true)
  attr(:scores, :map, required: true, doc: "score of each session, by id")
  attr(:return_to, :string, required: true)

  @spec past_sessions(map()) :: Phoenix.LiveView.Rendered.t()
  def past_sessions(assigns) do
    assigns = assign(assigns, :tubes, Enum.zip(assigns.sessions, ~w(sky leaf sand)))

    ~H"""
    <div :if={@tubes != []} class="home-tubes">
      <.pixel_tube
        :for={{{session, palette}, index} <- Enum.with_index(@tubes)}
        id={"home-tube-#{index}"}
        title={ListeningSession.title(session)}
        palette={palette}
        src={ListeningSession.cover_url(session)}
        score={rounded(@scores[session.id])}
        href={session_href(session.user.username, session.share_token, @return_to)}
      />
    </div>
    """
  end

  @doc """
  Renders the button of a card that keeps an album in the wantlist, already full when the album is in it.
  """
  attr(:album_id, :integer, required: true)
  attr(:in_wantlist, :boolean, required: true)

  @spec wantlist_action(map()) :: Phoenix.LiveView.Rendered.t()
  def wantlist_action(assigns) do
    assigns = assign(assigns, :label, if(assigns.in_wantlist, do: gettext("In your wantlist"), else: gettext("Add to wantlist")))

    ~H"""
    <button
      phx-click="add_album_to_wantlist"
      phx-value-album-id={@album_id}
      disabled={@in_wantlist}
      class="pixel-action"
      title={@label}
      aria-label={@label}
    >
      <.pixel_icon name="heart" />
    </button>
    """
  end

  @doc """
  Joins what is known of a line: "TOMORA, 30 October".
  """
  @spec line([String.t() | nil]) :: String.t()
  def line(parts), do: parts |> Enum.reject(&(&1 in [nil, ""])) |> Enum.join(", ")

  @doc """
  Formats the day of a date in the time zone of the user: "30 October".
  """
  @spec day(DateTime.t() | nil, String.t() | nil) :: String.t() | nil
  def day(nil, _zone), do: nil

  def day(at, zone) do
    local = local(at, zone)
    gettext("%{day} %{month}", day: local.day, month: month_in_sentence(local.month))
  end

  @doc """
  Formats the time of a date in the time zone of the user: "21:42".
  """
  @spec clock(DateTime.t(), String.t() | nil) :: String.t()
  def clock(at, zone), do: at |> local(zone) |> Calendar.strftime("%H:%M")

  # The zone is only known once the socket is connected
  defp local(at, nil), do: at
  defp local(at, zone), do: DateTime.shift_zone!(at, zone, Tzdata.TimeZoneDatabase)

  # Only English writes its months with a capital
  defp month_in_sentence(month) do
    if Gettext.get_locale(PremiereEcoute.Gettext) == "en", do: month(month), else: month |> month() |> String.downcase()
  end

  defp month(1), do: gettext("January")
  defp month(2), do: gettext("February")
  defp month(3), do: gettext("March")
  defp month(4), do: gettext("April")
  defp month(5), do: gettext("May")
  defp month(6), do: gettext("June")
  defp month(7), do: gettext("July")
  defp month(8), do: gettext("August")
  defp month(9), do: gettext("September")
  defp month(10), do: gettext("October")
  defp month(11), do: gettext("November")
  defp month(12), do: gettext("December")

  defp decimal(score), do: :erlang.float_to_binary(score / 1, decimals: 1)

  # A tube is narrow: a whole score goes without its decimal. The scores in words (smash, pass) do not fit
  defp rounded(score) when is_number(score), do: score |> decimal() |> String.replace_suffix(".0", "")
  defp rounded(_score), do: nil
end
