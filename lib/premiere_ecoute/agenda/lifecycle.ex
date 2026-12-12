defmodule PremiereEcoute.Agenda.Lifecycle do
  @moduledoc """
  Derives phase and sale states from stored statuses and the clock. Nothing here is stored.

  A phase with no `closes_at` closes when the next dated phase opens. The last one closes once the day of the
  sale's last show has passed in the sale's zone, and never by itself when the sale has no shows.
  """

  alias PremiereEcoute.Agenda.Sale
  alias PremiereEcoute.Agenda.Sale.Phase

  @type phase_state :: :announced | :upcoming | :open | :closed | :cancelled
  @type sale_state :: :open | :upcoming | :announced | :closed | :cancelled

  @doc """
  State of a sale at `now`, from its non-cancelled phases: open, then upcoming, then announced, then closed.
  A sale whose phases are all cancelled is cancelled.
  """
  @spec sale_state(Sale.t(), DateTime.t()) :: sale_state()
  def sale_state(sale, now) do
    states = sale.phases |> Enum.map(&phase_state(sale, &1, now)) |> Enum.reject(&(&1 == :cancelled))

    Enum.find([:open, :upcoming, :announced, :closed], :cancelled, &(&1 in states))
  end

  @doc "Phases sorted by opening, undated ones last."
  @spec ordered_phases(Sale.t()) :: [Phase.t()]
  def ordered_phases(sale) do
    Enum.sort_by(sale.phases, fn
      %Phase{opens_at: nil} -> {1, 0}
      %Phase{opens_at: opens_at} -> {0, DateTime.to_unix(opens_at)}
    end)
  end

  @doc """
  The phase a sale is about now, with its state: the latest open phase, else the next to open, else an announced
  one, else the last closed one, else a cancelled one. `nil` for a sale without phases.
  """
  @spec current_phase(Sale.t(), DateTime.t()) :: {Phase.t(), phase_state()} | nil
  def current_phase(sale, now) do
    phases = sale |> ordered_phases() |> Enum.map(&{&1, phase_state(sale, &1, now)})
    pick = fn state -> Enum.filter(phases, &match?({_, ^state}, &1)) end

    with [] <- Enum.reverse(pick.(:open)),
         [] <- pick.(:upcoming),
         [] <- pick.(:announced),
         [] <- Enum.reverse(pick.(:closed)) do
      List.first(phases)
    else
      [current | _] -> current
    end
  end

  @doc "Earliest future opening among the sale's non-cancelled phases, `nil` if none."
  @spec next_opening(Sale.t(), DateTime.t()) :: DateTime.t() | nil
  def next_opening(sale, now) do
    sale.phases
    |> Enum.filter(&((&1.status != :cancelled and &1.opens_at) && DateTime.after?(&1.opens_at, now)))
    |> Enum.map(& &1.opens_at)
    |> Enum.min(DateTime, fn -> nil end)
  end

  @doc "State of one phase of a sale at `now`."
  @spec phase_state(Sale.t(), Phase.t(), DateTime.t()) :: phase_state()
  def phase_state(_sale, %Phase{status: :cancelled}, _now), do: :cancelled
  def phase_state(_sale, %Phase{opens_at: nil}, _now), do: :announced

  def phase_state(sale, %Phase{opens_at: opens_at} = phase, now) do
    cond do
      DateTime.before?(now, opens_at) -> :upcoming
      closed?(closes_at(sale, phase), now) -> :closed
      true -> :open
    end
  end

  defp closed?(nil, _now), do: false
  defp closed?(closes_at, now), do: not DateTime.before?(now, closes_at)

  @doc """
  When a phase closes: its `closes_at`, else the next dated phase's opening, else the end of the last show day in
  the sale's zone. `nil` when it never closes by itself.
  """
  @spec closes_at(Sale.t(), Phase.t()) :: DateTime.t() | nil
  def closes_at(_sale, %Phase{closes_at: %DateTime{} = closes_at}), do: closes_at
  def closes_at(sale, %Phase{opens_at: nil}), do: last_show_end(sale)

  def closes_at(sale, %Phase{opens_at: opens_at}) do
    sale.phases
    |> Enum.reject(&(&1.status == :cancelled or is_nil(&1.opens_at)))
    |> Enum.map(& &1.opens_at)
    |> Enum.filter(&DateTime.after?(&1, opens_at))
    |> Enum.min(DateTime, fn -> last_show_end(sale) end)
  end

  defp last_show_end(%Sale{shows: []}), do: nil

  defp last_show_end(%Sale{shows: shows, timezone: timezone}) do
    shows
    |> Enum.map(& &1.date)
    |> Enum.max(Date)
    |> Date.add(1)
    |> NaiveDateTime.new!(~T[00:00:00])
    |> Timex.to_datetime(timezone)
    |> DateTime.shift_zone!("Etc/UTC", Tzdata.TimeZoneDatabase)
  end
end
