defmodule PremiereEcouteWeb.Agenda.Components do
  @moduledoc """
  Shared pieces of the agenda pages: phase labels, times in the viewer's and the announced zone, ticket stubs.
  """

  use PremiereEcouteWeb, :html

  alias PremiereEcoute.Agenda
  alias PremiereEcoute.Agenda.Sale.Phase

  @kinds [:general, :presale, :fan_club, :venue_members, :partner]

  @doc "The viewer's browser zone, sent as a LiveSocket connect param. `nil` before the socket connects."
  @spec browser_timezone(Phoenix.LiveView.Socket.t()) :: String.t() | nil
  def browser_timezone(socket) do
    with true <- Phoenix.LiveView.connected?(socket),
         zone when is_binary(zone) <- Phoenix.LiveView.get_connect_params(socket)["timezone"],
         true <- PremiereEcouteCore.Timezone.exists?(zone) do
      zone
    else
      _ -> nil
    end
  end

  @particles ~w(en de du des la le les sur sous lès)

  @doc """
  Displays a city stored normalised with capitals: "saint-denis" as "Saint-Denis", "aix-en-provence" as
  "Aix-en-Provence". Linking words stay lowercase unless they come first.
  """
  @spec city_name(String.t() | nil) :: String.t() | nil
  def city_name(nil), do: nil

  def city_name(city) do
    city
    |> String.split(~r/([\s\-'])/u, include_captures: true)
    |> Enum.with_index()
    |> Enum.map_join(fn
      {word, 0} -> capitalize(word)
      {word, _} when word in @particles -> word
      {word, _} -> capitalize(word)
    end)
  end

  defp capitalize(""), do: ""
  defp capitalize(word), do: String.upcase(String.first(word)) <> String.slice(word, 1..-1//1)

  @doc "Human name of a phase: its label when set, else its kind."
  @spec phase_name(Phase.t()) :: String.t()
  def phase_name(%Phase{label: label}) when is_binary(label) and label != "", do: label
  def phase_name(%Phase{kind: kind}), do: kind_label(kind)

  @doc "Human name of a phase kind."
  @spec kind_label(atom()) :: String.t()
  def kind_label(:general), do: gettext("General sale")
  def kind_label(:presale), do: gettext("Presale")
  def kind_label(:fan_club), do: gettext("Fan club")
  def kind_label(:venue_members), do: gettext("Venue members")
  def kind_label(:partner), do: gettext("Partner")

  @doc "Phase kinds as select options."
  @spec kind_options() :: [{String.t(), String.t()}]
  def kind_options, do: for(kind <- @kinds, do: {kind_label(kind), Atom.to_string(kind)})

  @doc """
  Formats a UTC time in the viewer's zone, with the announced zone beside it when they differ:
  "Fri 10 Jan, 16:00 (10:00 Paris time)".
  """
  @spec format_time(DateTime.t(), String.t(), String.t() | nil) :: String.t()
  def format_time(datetime, sale_zone, viewer_zone) when viewer_zone in [nil, sale_zone] do
    Calendar.strftime(shift(datetime, sale_zone), "%a %d %b %Y, %H:%M") <> " " <> zone_suffix(sale_zone)
  end

  def format_time(datetime, sale_zone, viewer_zone) do
    Calendar.strftime(shift(datetime, viewer_zone), "%a %d %b %Y, %H:%M") <>
      " (" <> Calendar.strftime(shift(datetime, sale_zone), "%H:%M") <> " " <> zone_suffix(sale_zone) <> ")"
  end

  @doc "Start of a day in a zone, as a UTC datetime."
  @spec midnight(Date.t(), String.t()) :: DateTime.t()
  def midnight(date, zone) do
    date
    |> NaiveDateTime.new!(~T[00:00:00])
    |> Timex.to_datetime(zone)
    |> DateTime.shift_zone!("Etc/UTC", Tzdata.TimeZoneDatabase)
  end

  @doc "Wall-clock time of a UTC datetime in a zone, as HH:MM."
  @spec clock(DateTime.t(), String.t()) :: String.t()
  def clock(datetime, zone), do: Calendar.strftime(shift(datetime, zone), "%H:%M")

  defp shift(datetime, zone), do: DateTime.shift_zone!(datetime, zone, Tzdata.TimeZoneDatabase)

  defp zone_suffix(zone) do
    city = zone |> String.split("/") |> List.last() |> String.replace("_", " ")
    gettext("%{city} time", city: city)
  end

  @doc "One line about a phase at `now`: when it opens, until when it is open, or that it is over."
  @spec phase_status(map()) :: Phoenix.LiveView.Rendered.t()
  attr :sale, :any, required: true
  attr :phase, :any, required: true
  attr :now, :any, required: true
  attr :zone, :string, default: nil

  def phase_status(assigns) do
    assigns =
      assign(assigns,
        state: Agenda.phase_state(assigns.sale, assigns.phase, assigns.now),
        closes_at: Agenda.closes_at(assigns.sale, assigns.phase)
      )

    ~H"""
    <span :if={@state == :upcoming}>
      {gettext("Opens %{time}", time: format_time(@phase.opens_at, @sale.timezone, @zone))}
    </span>
    <span :if={@state == :open && @closes_at}>
      {gettext("Open until %{time}", time: format_time(@closes_at, @sale.timezone, @zone))}
    </span>
    <span :if={@state == :open && !@closes_at}>{gettext("Open now")}</span>
    <span :if={@state == :announced}>{gettext("Date to be announced")}</span>
    <span :if={@state == :closed}>{gettext("Closed")}</span>
    <span :if={@state == :cancelled}>{gettext("Cancelled")}</span>
    """
  end

  @doc """
  A phase opening drawn as a ticket stub, coloured by phase kind. Without `at`, the date is to be announced.
  `compact` fits a calendar cell: time and phase on one line, then the headliner with a count of the others.
  """
  @spec ticket_stub(map()) :: Phoenix.LiveView.Rendered.t()
  attr :sale, :any, required: true
  attr :phase, :any, required: true
  attr :at, :any, default: nil
  attr :zone, :string, required: true
  attr :bookmarked, :boolean, default: false
  attr :compact, :boolean, default: false
  attr :class, :string, default: nil

  def ticket_stub(%{compact: true} = assigns) do
    ~H"""
    <.link
      navigate={~p"/agenda/#{@sale.id}"}
      class={[
        "agenda-stub agenda-stub--compact",
        "agenda-stub--#{@phase.kind}",
        @bookmarked && "agenda-stub--bookmarked",
        @class
      ]}
      title={stub_title(assigns)}
    >
      <span class="agenda-stub__body">
        <span class="agenda-stub__phase">
          <span :if={@at} class="agenda-stub__clock">{clock(@at, @zone)}</span>{phase_name(@phase)}
        </span>
        <span class="agenda-stub__artist">
          <.icon :if={@bookmarked} name="hero-bookmark-solid" class="agenda-stub__mark" />{headliner(@sale)}
        </span>
      </span>
    </.link>
    """
  end

  def ticket_stub(assigns) do
    ~H"""
    <.link
      navigate={~p"/agenda/#{@sale.id}"}
      class={["agenda-stub", "agenda-stub--#{@phase.kind}", @bookmarked && "agenda-stub--bookmarked", @class]}
      title={stub_title(assigns)}
    >
      <span class="agenda-stub__time">{if @at, do: clock(@at, @zone), else: gettext("TBA")}</span>
      <span class="agenda-stub__body">
        <span class="agenda-stub__artist">
          <.icon :if={@bookmarked} name="hero-bookmark-solid" class="agenda-stub__mark" />{Enum.map_join(
            @sale.artists,
            " · ",
            & &1.name
          )}
        </span>
        <span class="agenda-stub__phase">{phase_name(@phase)}</span>
      </span>
    </.link>
    """
  end

  # Headliner, then how many other artists share the bill: "Daft Punk +2".
  defp headliner(%{artists: [%{name: name}]}), do: name
  defp headliner(%{artists: [%{name: name} | others]}), do: "#{name}\u00A0+#{length(others)}"
  defp headliner(_sale), do: ""

  defp stub_title(%{sale: sale, phase: phase, at: at, zone: zone}) do
    Enum.join(
      [
        Enum.map_join(sale.artists, " · ", & &1.name),
        phase_name(phase),
        if(at, do: format_time(at, sale.timezone, zone), else: gettext("Date to be announced")),
        phase.platform
      ],
      "\n"
    )
  end
end
