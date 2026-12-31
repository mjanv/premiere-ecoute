defmodule PremiereEcouteWeb.Dates do
  @moduledoc """
  Dates in the language of the user: "Nov 20, 2026" in English, "20 nov. 2026" in French.
  """

  @names %{
    "fr" => %{
      months: ~w(janvier février mars avril mai juin juillet août septembre octobre novembre décembre),
      abbreviated_months: ~w(janv. févr. mars avr. mai juin juil. août sept. oct. nov. déc.),
      days: ~w(lundi mardi mercredi jeudi vendredi samedi dimanche),
      abbreviated_days: ~w(lun. mar. mer. jeu. ven. sam. dim.)
    },
    "it" => %{
      months: ~w(gennaio febbraio marzo aprile maggio giugno luglio agosto settembre ottobre novembre dicembre),
      abbreviated_months: ~w(gen feb mar apr mag giu lug ago set ott nov dic),
      days: ~w(lunedì martedì mercoledì giovedì venerdì sabato domenica),
      abbreviated_days: ~w(lun mar mer gio ven sab dom)
    },
    "pt" => %{
      months: ~w(janeiro fevereiro março abril maio junho julho agosto setembro outubro novembro dezembro),
      abbreviated_months: ~w(jan. fev. mar. abr. maio jun. jul. ago. set. out. nov. dez.),
      days: ~w(segunda-feira terça-feira quarta-feira quinta-feira sexta-feira sábado domingo),
      abbreviated_days: ~w(seg. ter. qua. qui. sex. sáb. dom.)
    }
  }

  # What the English formats become elsewhere: the day first, and a clock of 24 hours
  @formats [
    {"%B %d, %Y", "%-d %B %Y"},
    {"%b %d, %Y", "%-d %b %Y"},
    {"%d %b", "%-d %b"},
    {" at %H:%M", ", %H:%M"},
    {" at %I:%M:%S %p", ", %H:%M:%S"},
    {" at %I:%M %p", ", %H:%M"}
  ]

  @doc """
  Returns the day of a date: "Nov 20, 2026". Accepts what `PremiereEcouteCore.Date.date/1` does, and gives "-" for anything else.
  """
  @spec date(Date.t() | DateTime.t() | NaiveDateTime.t() | String.t() | any()) :: String.t()
  def date(value), do: value |> parse() |> strftime("%b %d, %Y")

  @doc """
  Returns the day and time of a date: "Nov 20, 2026 at 10:11 AM", or "-" when it is not one.
  """
  @spec datetime(DateTime.t() | NaiveDateTime.t() | String.t() | any()) :: String.t()
  def datetime(value), do: value |> parse() |> strftime("%b %d, %Y at %I:%M %p")

  @doc """
  Formats a date as `Calendar.strftime/2` does. The format is written for English, and follows the habits of the other languages.
  """
  @spec strftime(Calendar.date() | Calendar.datetime() | Calendar.naive_datetime() | nil, String.t()) :: String.t()
  def strftime(nil, _format), do: "-"

  def strftime(date, format) do
    case @names[Gettext.get_locale(PremiereEcoute.Gettext)] do
      nil ->
        Calendar.strftime(date, format)

      names ->
        Calendar.strftime(
          date,
          Enum.reduce(@formats, format, fn {english, local}, acc -> String.replace(acc, english, local) end),
          month_names: &Enum.at(names.months, &1 - 1),
          abbreviated_month_names: &Enum.at(names.abbreviated_months, &1 - 1),
          day_of_week_names: &Enum.at(names.days, &1 - 1),
          abbreviated_day_of_week_names: &Enum.at(names.abbreviated_days, &1 - 1)
        )
    end
  end

  defp parse(%struct{} = date) when struct in [Date, DateTime, NaiveDateTime], do: date

  defp parse(value) when is_binary(value) do
    case NaiveDateTime.from_iso8601(value) do
      {:ok, date} -> date
      _ -> nil
    end
  end

  defp parse(_value), do: nil
end
