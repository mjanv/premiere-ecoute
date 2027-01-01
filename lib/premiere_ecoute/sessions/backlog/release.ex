defmodule PremiereEcoute.Sessions.Backlog.Release do
  @moduledoc """
  What is known of a release date: a day, a month, a quarter, a year, or nothing.

  A release is the first day of its period with its precision, so that "the second quarter" never becomes the 1st of April. As a text, it is
  `2027-05-14`, `2027-05`, `2027-Q2` or `2027`.
  """

  @precisions [:day, :month, :quarter, :year, :unknown]

  @type precision :: :day | :month | :quarter | :year | :unknown
  @type t :: {Date.t() | nil, precision()}

  @doc "Every precision, the most precise first."
  @spec precisions() :: [precision()]
  def precisions, do: @precisions

  @doc "Reads a release from its text. Nothing is an unknown release."
  @spec parse(term()) :: {:ok, t()} | {:error, :invalid_release}
  def parse(nil), do: {:ok, {nil, :unknown}}

  def parse(text) when is_binary(text) do
    case String.trim(text) do
      "" -> {:ok, {nil, :unknown}}
      <<year::binary-4>> -> first_day(year, "01", "01", :year)
      <<year::binary-4, "-Q", quarter::binary-1>> when quarter in ~w(1 2 3 4) -> first_day(year, month(quarter), "01", :quarter)
      <<year::binary-4, "-", month::binary-2>> -> first_day(year, month, "01", :month)
      <<year::binary-4, "-", month::binary-2, "-", day::binary-2>> -> first_day(year, month, day, :day)
      _ -> {:error, :invalid_release}
    end
  end

  def parse(_other), do: {:error, :invalid_release}

  defp month("1"), do: "01"
  defp month("2"), do: "04"
  defp month("3"), do: "07"
  defp month("4"), do: "10"

  defp first_day(year, month, day, precision) do
    case Date.from_iso8601("#{year}-#{month}-#{day}") do
      {:ok, %Date{year: year} = date} when year >= 1900 -> {:ok, {date, precision}}
      _ -> {:error, :invalid_release}
    end
  end

  @doc "The text of a release, or `nil` when it is unknown."
  @spec format(t()) :: String.t() | nil
  def format({nil, _precision}), do: nil
  def format({date, :day}), do: Date.to_iso8601(date)
  def format({date, :month}), do: Calendar.strftime(date, "%Y-%m")
  def format({date, :quarter}), do: "#{date.year}-Q#{Date.quarter_of_year(date)}"
  def format({date, :year}), do: to_string(date.year)

  @doc "The last day of the period, or `nil` when it is unknown."
  @spec last_day(t()) :: Date.t() | nil
  def last_day({nil, _precision}), do: nil
  def last_day({date, :day}), do: date
  def last_day({date, :month}), do: Date.end_of_month(date)
  def last_day({date, :quarter}), do: date |> Date.shift(month: 2) |> Date.end_of_month()
  def last_day({date, :year}), do: Date.new!(date.year, 12, 31)

  @doc "Sorts releases by the end of their period, the most precise first, the unknown ones last."
  @spec sort_key(t()) :: {integer(), integer()}
  def sort_key({_date, precision} = release) do
    rank = Enum.find_index(@precisions, &(&1 == precision))

    case last_day(release) do
      nil -> {Date.to_gregorian_days(~D[9999-12-31]), rank}
      day -> {Date.to_gregorian_days(day), rank}
    end
  end
end
