defmodule PremiereEcouteWeb.Retrospective.PeriodHelpers do
  @moduledoc """
  Shared period navigation helpers for retrospective LiveViews.
  """

  use Gettext, backend: PremiereEcoute.Gettext

  alias PremiereEcouteWeb.Dates

  @doc """
  Parses a year string into an integer. Returns nil if invalid or out of range.
  """
  @spec parse_year(String.t() | any()) :: integer() | nil
  def parse_year(year_str) when is_binary(year_str) do
    case Date.from_iso8601("#{year_str}-01-01") do
      {:ok, %Date{year: year}} when year >= 2020 and year <= 2030 -> year
      _ -> nil
    end
  end

  def parse_year(_), do: nil

  @doc """
  Parses a month string into an integer. Returns nil if invalid or out of range.
  """
  @spec parse_month(String.t() | any()) :: integer() | nil
  def parse_month(month_str) when is_binary(month_str) do
    case Date.from_iso8601("2024-#{String.pad_leading(month_str, 2, "0")}-01") do
      {:ok, %Date{month: month}} when month >= 1 and month <= 12 -> month
      _ -> nil
    end
  end

  def parse_month(_), do: nil

  @doc """
  Builds URL query params map for the given period, year, and month.
  """
  @spec build_params(:all | :month | :year, integer(), integer()) :: map()
  def build_params(:all, _year, _month), do: %{"period" => "all"}

  def build_params(period, year, month) do
    params = %{"period" => Atom.to_string(period), "year" => Integer.to_string(year)}

    if period == :month do
      Map.put(params, "month", Integer.to_string(month))
    else
      params
    end
  end

  @doc """
  Returns a reversed list of years from 2020 to the current year.
  """
  @spec get_available_years() :: list(integer())
  def get_available_years do
    current_year = DateTime.utc_now().year
    2020..current_year |> Enum.to_list() |> Enum.reverse()
  end

  @doc """
  Returns the name of a period, as the pager of the page shows it.
  """
  @spec period_label(:all | :month | :year, integer(), integer()) :: String.t()
  def period_label(:all, _year, _month), do: gettext("All time")
  def period_label(:year, year, _month), do: to_string(year)
  def period_label(:month, year, month), do: year |> Date.new!(month, 1) |> Dates.strftime("%B %Y") |> capitalize()

  defp capitalize(<<first::utf8, rest::binary>>), do: String.upcase(<<first::utf8>>) <> rest

  @doc """
  Keeps the first session of each album of a cover wall, with the number of its sessions in `:sessions_count`.
  """
  @spec once_per_album([map()]) :: [map()]
  def once_per_album(items) do
    counts = Enum.frequencies_by(items, & &1.album.id)

    items
    |> Enum.uniq_by(& &1.album.id)
    |> Enum.map(&Map.put(&1, :sessions_count, counts[&1.album.id]))
  end

  @doc "Returns how many sessions an entry of a cover wall stands for."
  @spec sessions_count(map()) :: pos_integer()
  def sessions_count(item), do: Map.get(item, :sessions_count, 1)

  @doc """
  Returns the attributes of the tile of an entry of the cover walls, given what the wall shows.
  """
  @spec cover(:album | :track | :playlist | :clip, map()) :: map()
  def cover(:album, %{album: album}), do: tile(album.cover_url, album.name, album.artist)
  def cover(:playlist, %{playlist: playlist}), do: tile(playlist.cover_url, playlist.title, playlist.owner_name)
  def cover(_source, %{single: single}), do: tile(single.cover_url, single.name, single.artist)

  defp tile(src, title, subtitle), do: %{src: src, alt: title, title: title, subtitle: subtitle && to_string(subtitle)}
end
