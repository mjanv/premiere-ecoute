defmodule PremiereEcoute.Sessions.Backlog.Services.PlanningCalendar do
  @moduledoc """
  Renders the public planning of a streamer as an iCalendar feed (RFC 5545), for the calendar apps that subscribe to it.

  A planning has days and no hours: each album is an event that lasts the whole day.
  """

  alias PremiereEcoute.Sessions.Backlog.Entry

  # In bytes, without the line break
  @line 75

  @doc "Renders entries with their day. `url` is the page of the planning."
  @spec render(String.t(), [{Date.t(), Entry.t()}], String.t()) :: String.t()
  def render(username, entries, url) do
    [
      "BEGIN:VCALENDAR",
      "VERSION:2.0",
      "PRODID:-//Premiere Ecoute//Planning//EN",
      "CALSCALE:GREGORIAN",
      "METHOD:PUBLISH",
      "X-WR-CALNAME:#{escape("#{username} - Premiere Ecoute")}",
      "REFRESH-INTERVAL;VALUE=DURATION:PT1H",
      "X-PUBLISHED-TTL:PT1H",
      Enum.map(entries, &event(&1, url)),
      "END:VCALENDAR"
    ]
    |> List.flatten()
    |> Enum.map_join(&(fold(&1) <> "\r\n"))
  end

  defp event({day, %Entry{} = entry}, url) do
    [
      "BEGIN:VEVENT",
      "UID:planning-#{entry.id}@premiere-ecoute.fr",
      "DTSTAMP:#{Calendar.strftime(entry.updated_at, "%Y%m%dT%H%M%SZ")}",
      "DTSTART;VALUE=DATE:#{date(day)}",
      "DTEND;VALUE=DATE:#{day |> Date.add(1) |> date()}",
      "SUMMARY:#{[entry.artist, entry.name] |> Enum.reject(&is_nil/1) |> Enum.join(" - ") |> escape()}",
      "URL:#{url}",
      "TRANSP:TRANSPARENT",
      "END:VEVENT"
    ]
  end

  defp date(day), do: Date.to_iso8601(day, :basic)

  defp escape(text) do
    text
    |> String.replace(["\\", ";", ","], &"\\#{&1}")
    |> String.replace(["\r\n", "\n", "\r"], "\\n")
  end

  # A long line goes on after a line break and a space, never in the middle of a letter
  defp fold(line) do
    {lines, last} =
      line
      |> String.graphemes()
      |> Enum.reduce({[], ""}, fn letter, {lines, current} ->
        if byte_size(current) + byte_size(letter) > @line,
          do: {[current | lines], " " <> letter},
          else: {lines, current <> letter}
      end)

    [last | lines] |> Enum.reverse() |> Enum.join("\r\n")
  end
end
