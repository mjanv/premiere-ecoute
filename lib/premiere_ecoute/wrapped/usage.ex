defmodule PremiereEcoute.Wrapped.Usage do
  @moduledoc """
  How the Wrappeds of a year are played, read from the event store: durable, unlike the Prometheus metrics.

  The openings and shares of viewers are counted from their own events, older than the ones that follow each card.
  """

  alias PremiereEcoute.Events.WrappedCardSeen
  alias PremiereEcoute.Events.WrappedShared
  alias PremiereEcoute.Events.WrappedViewed
  alias PremiereEcoute.Repo

  @typedoc "One kind of Wrapped: `plays` by `people`; among the `followed` plays, those whose cards are recorded, `finished` ones reached the last card."
  @type totals :: %{plays: integer(), people: integer(), followed: integer(), finished: integer()}

  @typedoc "One type of card: the plays that reached it, and the median time it stayed on screen (`nil` when no card ever followed it)."
  @type card :: %{kind: String.t(), card: String.t(), plays: integer(), seconds: float() | nil}

  @type play :: %{
          play: String.t(),
          kind: String.t(),
          username: String.t() | nil,
          streamer: String.t() | nil,
          started_at: DateTime.t(),
          seconds: float(),
          last_card: String.t(),
          position: integer(),
          total: integer()
        }

  @type t :: %{viewer: totals(), streamer: totals(), shares: integer(), cards: [card()], plays: [play()]}

  @latest 20

  # The cards of the year, each with the time until the next one of its play
  @seen """
  WITH seen AS (
    SELECT (data->>'id')::bigint AS user_id, data->>'play' AS play, data->>'kind' AS kind, data->>'card' AS card,
           (data->>'position')::int AS position, (data->>'total')::int AS total, (data->>'streamer_id')::bigint AS streamer_id,
           created_at, lead(created_at) OVER (PARTITION BY data->>'play' ORDER BY created_at) - created_at AS stay
    FROM event_store.events
    WHERE event_type = $1 AND data->>'year' = $2
  )
  """

  @doc "The usage of the Wrappeds of a year, with its #{@latest} latest plays."
  @spec of_year(integer()) :: t()
  def of_year(year) do
    followed = followed(year)
    {plays, people} = count(WrappedViewed, year)
    {shares, _people} = count(WrappedShared, year)
    none = %{plays: 0, people: 0, followed: 0, finished: 0}

    %{
      viewer: Map.merge(followed["viewer"] || none, %{plays: plays, people: people}),
      streamer: followed["streamer"] || none,
      shares: shares,
      cards: cards(year),
      plays: latest(year)
    }
  end

  defp followed(year) do
    """
    #{@seen}
    SELECT kind, count(DISTINCT play), count(DISTINCT user_id), count(DISTINCT play) FILTER (WHERE position = total)
    FROM seen GROUP BY kind
    """
    |> rows(WrappedCardSeen, year)
    |> Map.new(fn [kind, plays, people, finished] ->
      {kind, %{plays: plays, people: people, followed: plays, finished: finished}}
    end)
  end

  defp cards(year) do
    """
    #{@seen}
    SELECT kind, card, count(DISTINCT play), (percentile_cont(0.5) WITHIN GROUP (ORDER BY extract(epoch FROM stay)::float))::float
    FROM seen GROUP BY kind, card ORDER BY kind DESC, avg(position)
    """
    |> rows(WrappedCardSeen, year)
    |> Enum.map(fn [kind, card, plays, seconds] -> %{kind: kind, card: card, plays: plays, seconds: seconds} end)
  end

  defp latest(year) do
    """
    #{@seen}, plays AS (
      SELECT play, min(kind) AS kind, min(user_id) AS user_id, min(streamer_id) AS streamer_id, min(created_at) AS started_at,
             extract(epoch FROM max(created_at) - min(created_at))::float AS seconds,
             (array_agg(card ORDER BY position DESC))[1] AS last_card, max(position) AS position, max(total) AS total
      FROM seen GROUP BY play
    )
    SELECT p.play, p.kind, u.username, s.username, p.started_at, p.seconds, p.last_card, p.position, p.total
    FROM plays p LEFT JOIN users u ON u.id = p.user_id LEFT JOIN users s ON s.id = p.streamer_id
    ORDER BY p.started_at DESC LIMIT #{@latest}
    """
    |> rows(WrappedCardSeen, year)
    |> Enum.map(fn row ->
      [:play, :kind, :username, :streamer, :started_at, :seconds, :last_card, :position, :total] |> Enum.zip(row) |> Map.new()
    end)
  end

  defp count(event, year) do
    [[events, people]] =
      rows(
        "SELECT count(*), count(DISTINCT data->>'id') FROM event_store.events WHERE event_type = $1 AND data->>'year' = $2",
        event,
        year
      )

    {events, people}
  end

  defp rows(sql, event, year), do: Repo.query!(sql, [Atom.to_string(event), to_string(year)]).rows
end
