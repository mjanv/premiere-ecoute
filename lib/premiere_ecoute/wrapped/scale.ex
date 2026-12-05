defmodule PremiereEcoute.Wrapped.Scale do
  @moduledoc """
  Vote scales brought to /10, so that sessions voted on different scales compare.

  A scale is known by its highest option. Text scales (smash or pass) and numeric scales that do not fit on /10 have none, and give no score (same rule as `Report.generate/1`).
  """

  @doc "The highest option of a numeric scale, `nil` for a text scale or a scale above 10."
  @spec of([String.t()] | nil) :: pos_integer() | nil
  def of(options) do
    with [_ | _] <- options,
         parsed = Enum.map(options, &Integer.parse/1),
         true <- Enum.all?(parsed, &match?({_, ""}, &1)),
         max when max in 1..10 <- parsed |> Enum.map(&elem(&1, 0)) |> Enum.max() do
      max
    else
      _ -> nil
    end
  end

  @doc "A vote or an average on a scale, on /10 and rounded to a tenth. `nil` without a scale or a numeric value."
  @spec normalize(number() | String.t() | nil, pos_integer() | nil) :: float() | nil
  def normalize(_value, nil), do: nil

  def normalize(value, scale) when is_binary(value) do
    case Float.parse(value) do
      {number, ""} -> normalize(number, scale)
      _ -> nil
    end
  end

  def normalize(value, scale) when is_number(value), do: Float.round(value / scale * 10, 1)
  def normalize(_value, _scale), do: nil
end
