defmodule PremiereEcouteWeb.Months do
  @moduledoc """
  The months of the calendars, each named by its first day and written "2027-05" in the address of a page.
  """

  @doc "Reads the month of an address, `nil` when it is not one."
  @spec parse(any()) :: Date.t() | nil
  def parse(<<year::binary-size(4), "-", month::binary-size(2)>>) do
    with {y, ""} <- Integer.parse(year), {m, ""} <- Integer.parse(month), {:ok, date} <- Date.new(y, m, 1) do
      date
    else
      _ -> nil
    end
  end

  def parse(_), do: nil

  @doc "Writes the month of a day for an address."
  @spec to_param(Date.t()) :: String.t()
  def to_param(date), do: Calendar.strftime(date, "%Y-%m")

  @doc "The month after."
  @spec next(Date.t()) :: Date.t()
  def next(month), do: month |> Date.end_of_month() |> Date.add(1)

  @doc "The month before."
  @spec previous(Date.t()) :: Date.t()
  def previous(month), do: month |> Date.beginning_of_month() |> Date.add(-1) |> Date.beginning_of_month()
end
