defmodule PremiereEcouteWeb.Sessions.Components.BacklogComponents do
  @moduledoc """
  What the backlog, the planning and the page of a new session share to show an album to listen to, released or not.
  """

  use PremiereEcouteWeb, :html

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.Backlog.Entry
  alias PremiereEcoute.Sessions.Backlog.Release
  alias PremiereEcouteWeb.Agenda.Components, as: Agenda

  @doc "The timezone of the days of a streamer: the one of their browser, or of their profile until it is known."
  @spec timezone(Phoenix.LiveView.Socket.t()) :: String.t()
  def timezone(socket),
    do: Agenda.browser_timezone(socket) || Accounts.profile(socket.assigns.current_scope.user, [:timezone], "UTC")

  @doc "The current day in a timezone."
  @spec today(String.t()) :: Date.t()
  def today(timezone), do: timezone |> DateTime.now!(Tzdata.TimeZoneDatabase) |> DateTime.to_date()

  @doc "Title of an entry: its album, or its artist as long as the album has no title."
  @spec pick_title(Entry.t()) :: String.t()
  def pick_title(%Entry{name: nil, artist: artist}), do: artist
  def pick_title(%Entry{name: name}), do: name

  @doc "What goes under the title of an entry."
  @spec pick_subtitle(Entry.t()) :: String.t()
  def pick_subtitle(%Entry{name: nil}), do: gettext("Album to come")
  def pick_subtitle(%Entry{artist: artist}), do: artist

  @doc "Whether the title or the artist of an entry has a text in it, whatever the case and the accents."
  @spec pick_matches?(Entry.t(), String.t()) :: boolean()
  def pick_matches?(_pick, ""), do: true
  def pick_matches?(pick, query), do: String.contains?(simplify("#{pick.name} #{pick.artist}"), simplify(query))

  defp simplify(text), do: text |> String.normalize(:nfd) |> String.replace(~r/\p{Mn}/u, "") |> String.downcase() |> String.trim()

  @doc """
  What is known of a release, as vague as it is: "May 14, 2027", "~ May 14, 2027", "May 2027", "Q2 2027", "2027" or "No date".
  """
  @spec release_label(Entry.t()) :: String.t()
  def release_label(%Entry{release_estimated: true, release_date: %Date{} = date}),
    do: "~ " <> Dates.strftime(date, "%B %d, %Y")

  def release_label(%Entry{} = pick), do: pick |> Entry.release() |> period_label()

  @doc "Name of a period of release."
  @spec period_label(Release.t()) :: String.t()
  def period_label({nil, _precision}), do: gettext("No date")
  def period_label({date, :day}), do: Dates.strftime(date, "%B %d, %Y")
  def period_label({date, :month}), do: date |> Dates.strftime("%B %Y") |> capitalize()
  def period_label({date, :quarter}), do: gettext("Q%{quarter} %{year}", quarter: Date.quarter_of_year(date), year: date.year)
  def period_label({date, :year}), do: to_string(date.year)

  defp capitalize(<<first::utf8, rest::binary>>), do: String.upcase(<<first::utf8>>) <> rest

  @doc "The day of an entry in the planning, in words."
  @spec planned_label(Entry.t(), Date.t()) :: String.t()
  def planned_label(%Entry{planned_on: day} = pick, today) do
    cond do
      day == today -> gettext("Today")
      Backlog.missed?(pick, today) -> gettext("Not streamed on %{date}", date: Dates.strftime(day, "%d %b"))
      true -> Dates.strftime(day, "%a") <> " " <> Dates.strftime(day, "%d %b")
    end
  end

  @doc "Who suggested an entry, if it was a viewer."
  @spec suggested_by(Entry.t()) :: String.t() | nil
  def suggested_by(%Entry{source: :viewer, submitter: name}) when name not in [nil, ""],
    do: gettext("suggested by %{name}", name: name)

  def suggested_by(%Entry{source: :viewer}), do: gettext("suggested by a viewer")
  def suggested_by(_pick), do: nil

  @doc "What may go wrong with an entry on the day it is planned, in words."
  @spec warning_labels(Entry.t()) :: [String.t()]
  def warning_labels(pick), do: pick |> Backlog.warnings() |> Enum.map(&warning_label/1)

  @doc "First day an entry can be listened to for sure, from what is known of its release."
  @spec released_by(Entry.t()) :: Date.t() | nil
  def released_by(%Entry{album_id: nil, release_date: %Date{}} = pick), do: pick |> Entry.release() |> Release.last_day()
  def released_by(_pick), do: nil

  defp warning_label(:before_release), do: gettext("Planned before its release")
  defp warning_label(:to_find), do: gettext("To find")
  defp warning_label(:unconfirmed_release), do: gettext("Release date to confirm")

  @doc "Renders what may go wrong with an entry on the day it is planned."
  @spec pick_warnings(map()) :: Phoenix.LiveView.Rendered.t()
  attr :pick, :any, required: true

  def pick_warnings(assigns) do
    ~H"""
    <span :for={label <- warning_labels(@pick)} class="board-label board-label-warning">{label}</span>
    """
  end

  @doc "Renders an address to share, with a button to copy it."
  @spec link_to_copy(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :url, :string, required: true
  attr :label, :string, default: nil

  def link_to_copy(assigns) do
    ~H"""
    <div class="board-line flex items-center gap-4 py-4">
      <div class="min-w-0 flex-1">
        <b :if={@label} class="block">{@label}</b>
        <code id={@id} class="block break-all">{@url}</code>
      </div>
      <.button
        id={"copy-#{@id}"}
        type="button"
        variant="outline"
        onclick={"navigator.clipboard.writeText('#{@url}')"}
        title={gettext("Copy to clipboard")}
      >
        {gettext("Copy")}
      </.button>
    </div>
    """
  end

  @doc "Link to start a session with an entry."
  @spec start_path(Entry.t()) :: String.t()
  def start_path(%Entry{id: id}), do: ~p"/sessions/new?#{[entry: id]}"

  @doc "Renders an album to choose in a list."
  @spec album_choice(map()) :: Phoenix.LiveView.Rendered.t()
  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  attr :cover, :string, default: nil
  attr :fact, :string, default: nil
  attr :rest, :global

  def album_choice(assigns) do
    ~H"""
    <button type="button" class="board-drop-item" {@rest}>
      <.cover src={@cover} class="w-12 h-12 object-cover shrink-0" />
      <span class="min-w-0 flex-1">
        <b class="block truncate">{@title}</b>
        <span :if={@subtitle} class="block truncate board-soft">{@subtitle}</span>
      </span>
      <span :if={@fact} class="board-soft shrink-0">{@fact}</span>
    </button>
    """
  end
end
