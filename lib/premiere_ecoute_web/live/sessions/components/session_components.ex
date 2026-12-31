defmodule PremiereEcouteWeb.Sessions.Components.SessionComponents do
  @moduledoc """
  Listening session UI components.

  Provides reusable Phoenix components for displaying session details including source information (album/playlist), statistics, voting interface, vote distribution graphs, progress tracking, and visibility controls.
  """

  use Phoenix.Component
  use Gettext, backend: PremiereEcoute.Gettext

  import PremiereEcouteWeb.Components.Board, only: [board_setting: 1, board_switch: 1]
  import PremiereEcouteWeb.Components.Images, only: [cover: 1]

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcouteWeb.Dates

  @doc """
  Renders the header of the dashboard over the cover: what is listened to, by whom and when.
  """
  @spec dashboard_header(map()) :: Phoenix.LiveView.Rendered.t()
  attr :listening_session, :map, required: true

  def dashboard_header(%{listening_session: session} = assigns) do
    assigns = assign(assigns, cover: ListeningSession.cover_url(session), artist: artist(session), facts: facts(session))

    ~H"""
    <header class="dashboard-header relative z-10 max-w-7xl mx-auto px-6 pt-8 pb-6 flex flex-col md:flex-row md:items-end gap-6">
      <div :if={@cover} class="w-32 md:w-44 shrink-0"><.cover src={@cover} class="w-full aspect-square object-cover" /></div>
      <div class="min-w-0 flex-1">
        <h1 class="text-4xl font-bold leading-tight">
          <button
            :if={@listening_session.source == :album}
            type="button"
            class="text-left cursor-pointer hover:text-purple-300"
            phx-click="open_wikipedia"
            phx-value-artist={@artist}
            phx-value-album={@listening_session.album.name}
          >
            {ListeningSession.title(@listening_session)}
          </button>
          <span :if={@listening_session.source != :album}>{ListeningSession.title(@listening_session)}</span>
        </h1>
        <button
          :if={@artist}
          type="button"
          class="text-xl text-purple-300 cursor-pointer hover:text-purple-100"
          phx-click="open_wikipedia"
          phx-value-artist={@artist}
        >
          {@artist}
        </button>
      </div>
      <dl class="grid grid-cols-2 gap-x-8 gap-y-3 shrink-0 md:max-w-80">
        <div :for={{label, value} <- @facts} class="min-w-0">
          <dt class="text-white/90">{label}</dt>
          <dd class="text-lg font-bold">{value}</dd>
        </div>
      </dl>
    </header>
    """
  end

  defp artist(%{source: :album, album: album}), do: to_string(album.artist)
  defp artist(%{source: source, single: single}) when source in [:track, :clip], do: to_string(single.artist)
  defp artist(_session), do: nil

  defp facts(session) do
    listened = [{gettext("Streamer"), session.user.username}, {gettext("Listened on"), Dates.date(session.inserted_at)}]

    case session do
      %{source: :album, album: album} ->
        [
          {gettext("Released"), Dates.date(album.release_date)},
          {gettext("Tracks"), album.total_tracks},
          {gettext("Duration"), PremiereEcouteCore.Duration.duration(Album.total_duration(album))},
          List.last(listened)
        ]

      %{source: :playlist, playlist: playlist} ->
        [{gettext("Owner"), playlist.owner_name}, {gettext("Tracks"), length(playlist.tracks || [])} | listened]

      %{source: source, single: single} when source in [:track, :clip] ->
        [{gettext("Duration"), PremiereEcouteCore.Duration.timer(single.duration_ms)} | listened]

      _ ->
        listened
    end
  end

  @doc """
  Whether there is a curve of the notes to draw. A session that is live gets it from the start.
  """
  @spec trends?(map(), ListeningSession.t()) :: boolean()
  def trends?(%{ok?: true, result: trends}, %{status: :stopped}), do: Enum.count(trends) > 1
  def trends?(_trends, %{status: status}), do: status != :stopped

  @doc """
  Whether a track received votes. Not while the report is loading.
  """
  @spec voted?(map(), map(), ListeningSession.t()) :: boolean()
  def voted?(%{ok?: true, result: report}, track, session) do
    track.id |> track_vote_distribution(report, session) |> Enum.any?(fn {_option, votes} -> votes > 0 end)
  end

  def voted?(_report, _track, _session), do: false

  attr :report, :any, required: true
  attr :key, :string, required: true
  attr :legend, :string, required: true
  attr :base, :string, required: false, default: nil
  attr :show, :boolean, required: false, default: true

  @spec session_stat(map()) :: Phoenix.LiveView.Rendered.t()
  def session_stat(assigns) do
    ~H"""
    <%= if @show do %>
      <div class="board-stat">
        <div class="text-3xl font-extrabold">
          <.async_result :let={report} assign={@report}>
            <:loading>--</:loading>
            <:failed>--</:failed>
            <%= case session_average_score2(report, @key) do %>
              <% score when is_number(score) -> %>
                {score}

                <%= if @base do %>
                  <span class="text-lg board-soft">/{@base}</span>
                <% end %>
              <% score when is_binary(score) -> %>
                {score}
            <% end %>
          </.async_result>
        </div>
        <div class="board-soft">{@legend}</div>
      </div>
    <% end %>
    """
  end

  @doc """
  Retrieves session average score for a metric.

  Returns the score value from session summary for the specified key, or "-" if unavailable.
  """
  @spec session_average_score2(map() | nil, String.t()) :: String.t() | number()
  def session_average_score2(nil, _), do: "-"

  def session_average_score2(%{session_summary: summary}, key) do
    case summary[key] do
      nil -> "-"
      score -> score
    end
  end

  attr :checked, :boolean, required: true
  attr :legend, :string, required: true
  attr :rest, :global

  @spec session_toggle(map()) :: Phoenix.LiveView.Rendered.t()
  def session_toggle(%{legend: ""} = assigns) do
    ~H"""
    <.board_switch checked={!!@checked} label={gettext("Transcribe")} {@rest} />
    """
  end

  def session_toggle(assigns) do
    ~H"""
    <.board_setting title={@legend}><.board_switch checked={!!@checked} label={@legend} {@rest} /></.board_setting>
    """
  end

  attr :value, :integer, required: true
  attr :at, :any, required: true
  attr :rest, :global

  @spec next_track(map()) :: Phoenix.LiveView.Rendered.t()
  def next_track(assigns) do
    fill = if assigns.value && assigns.value > 0, do: round(assigns.value / 15 * 100), else: 0
    assigns = assign(assigns, :fill, fill)

    ~H"""
    <div class="flex items-center gap-3">
      <span class="text-purple-200 text-sm font-medium whitespace-nowrap shrink-0">
        <%= if @at do %>
          {gettext("Next track in")}
        <% else %>
          {gettext("Next track in")}
          <span class={["ml-1", if(@value == 0, do: "text-white/30", else: "text-purple-300")]}>
            {if @value == 0, do: gettext("Off"), else: "#{@value}s"}
          </span>
        <% end %>
      </span>
      <%= if @at do %>
        <div
          id="next-track-timer"
          phx-hook="NextTrackTimer"
          data-next-track-at={DateTime.to_iso8601(@at)}
        >
          <span class="text-sm font-bold text-purple-300 tabular-nums" id="timer-display">
            --:--
          </span>
        </div>
      <% else %>
        <form phx-change="update_next_track" class="flex items-center flex-1">
          <style>
            #next-track-slider {
              -webkit-appearance: none;
              appearance: none;
              width: 100%;
              height: 8px;
              border-radius: 4px;
              outline: none;
              cursor: pointer;
              background: linear-gradient(
                to right,
                #e83e8c 0%,
                #e83e8c <%= @fill %>%,
                rgba(255,255,255,0.12) <%= @fill %>%,
                rgba(255,255,255,0.12) 100%
              );
            }
            #next-track-slider::-webkit-slider-thumb {
              -webkit-appearance: none;
              appearance: none;
              width: 16px;
              height: 16px;
              border-radius: 50%;
              background: #fff;
              border: 2px solid #e83e8c;
              cursor: pointer;
              transition: transform 0.15s ease;
            }
            #next-track-slider::-webkit-slider-thumb:hover {
              transform: scale(1.2);
            }
            #next-track-slider::-moz-range-thumb {
              width: 16px;
              height: 16px;
              border-radius: 50%;
              background: #fff;
              border: 2px solid #e83e8c;
              cursor: pointer;
            }
            #next-track-slider::-moz-range-track {
              height: 8px;
              border-radius: 4px;
              background: rgba(255,255,255,0.12);
            }
            #next-track-slider::-moz-range-progress {
              height: 8px;
              border-radius: 4px;
              background: #e83e8c;
            }
          </style>
          <input
            type="range"
            name="next_track"
            min="0"
            max="15"
            step="1"
            value={@value}
            id="next-track-slider"
            phx-debounce="300"
            class="flex-1"
          />
        </form>
      <% end %>
    </div>
    """
  end

  attr :listening_session, :any, required: true
  attr :user_current_rating, :string, required: true
  attr :open_vote, :boolean, required: true

  @spec vote_bar(map()) :: Phoenix.LiveView.Rendered.t()
  def vote_bar(assigns) do
    ~H"""
    <%= if @listening_session.status == :active do %>
      <div class="board p-3 mb-6">
        <div class="flex items-center justify-center space-x-3">
          <span class="text-s text-white-300 whitespace-nowrap">
            {gettext("Your rating")}
          </span>
          <div class="flex space-x-1">
            <%= for rating <- @listening_session.vote_options do %>
              <button
                phx-click="vote_track"
                phx-value-rating={rating}
                disabled={not @open_vote}
                class={[
                  "px-2 py-1 text-sm rounded border transition-colors min-w-[32px]",
                  if(ListeningSession.playing?(@listening_session),
                    do: [
                      "bg-gray-700 border-gray-600 text-gray-300 hover:bg-purple-500/20 hover:border-purple-400 hover:text-purple-300",
                      if(@user_current_rating == rating, do: "bg-purple-600 border-purple-500 text-white", else: "")
                    ],
                    else: "bg-gray-800 border-gray-700 text-gray-600 cursor-not-allowed opacity-50"
                  )
                ]}
              >
                {rating}
              </button>
            <% end %>
          </div>
        </div>
      </div>
    <% end %>
    """
  end

  @doc """
  Renders the average note over the session in lamps, on a scale around the notes it went through.
  """
  @spec note_graph(map()) :: Phoenix.LiveView.Rendered.t()
  attr :listening_session, :any, required: true
  attr :trends, :any, required: true

  def note_graph(assigns) do
    ~H"""
    <.async_result :let={trends} assign={@trends}>
      <:loading>
        <div class="note-graph"></div>
      </:loading>
      <:failed>
        <div class="note-graph board-soft">{gettext("Could not load vote trends.")}</div>
      </:failed>

      <% curve = note_curve(trends, @listening_session) %>
      <div id="note-graph" class="note-graph">
        <div class="note-graph-scale"><span>{curve.max}</span><span>{curve.min}</span></div>
        <div class="note-graph-lamps" aria-hidden="true">
          <i :for={lit <- curve.lamps} style={"--lit: #{lit}"}></i>
        </div>
        <div :if={curve.from} class="note-graph-time">
          <span>{curve.from}m</span><span :if={curve.to > curve.from}>{curve.to}m</span>
        </div>
      </div>
    </.async_result>
    """
  end

  @note_columns 90
  @note_rows 6
  # A small move must not look like a big one
  @note_range 3

  defp note_curve(trends, session) do
    bounds = note_bounds(session.vote_options)

    case Enum.to_list(trends) do
      [] ->
        {min, max} = bounds
        %{min: min, max: max, lamps: List.duplicate(0, @note_columns), from: nil}

      [{first, _} | _] = trends ->
        start = if session.started_at && elapsed(first, session.started_at) >= 0, do: session.started_at, else: first
        points = Enum.map(trends, fn {at, note} -> {elapsed(at, start), note} end)
        {from, _} = List.first(points)
        {to, _} = List.last(points)
        {lowest, highest} = trends |> Enum.map(&elem(&1, 1)) |> Enum.min_max()
        {min, max} = widen({floor(lowest), ceil(highest)}, bounds)

        lamps =
          for column <- 0..(@note_columns - 1) do
            note = note_at(points, from + column * (to - from) / (@note_columns - 1))
            1 + round((note - min) * (@note_rows - 1) / max(max - min, 1))
          end

        %{
          min: min,
          max: max,
          lamps: lamps,
          from: round(from / 60),
          to: round(to / 60)
        }
    end
  end

  defp widen({min, max}, {lowest, highest}) when max - min < @note_range and (max < highest or min > lowest) do
    max = min(max + 1, highest)
    min = if max - min < @note_range, do: max(min - 1, lowest), else: min
    widen({min, max}, {lowest, highest})
  end

  defp widen(bounds, _limits), do: bounds

  defp note_at([{_, note}], _at), do: note

  defp note_at([{from, note}, {to, next} | _], at) when at <= to,
    do: note + (next - note) * (at - from) / max(to - from, 1)

  defp note_at([_ | points], at), do: note_at(points, at)

  # Postgres gives the minutes without a time zone, in UTC
  defp elapsed(%NaiveDateTime{} = at, start), do: at |> DateTime.from_naive!("Etc/UTC") |> elapsed(start)
  defp elapsed(at, %NaiveDateTime{} = start), do: elapsed(at, DateTime.from_naive!(start, "Etc/UTC"))
  defp elapsed(at, start), do: DateTime.diff(at, start)

  defp note_bounds(options) do
    case for(option <- options, {note, ""} <- [Integer.parse(option)], do: note) do
      [] -> {1, 5}
      notes -> Enum.min_max(notes)
    end
  end

  @doc """
  Renders vote distribution bar chart for a track.

  Displays vote counts for each rating option as vertical bars with heights proportional to vote counts.
  """
  @spec distribution_graph(map()) :: Phoenix.LiveView.Rendered.t()
  def distribution_graph(assigns) do
    assigns = assign_new(assigns, :track, fn -> nil end)

    ~H"""
    <.async_result :let={report} assign={@report}>
      <:loading>
        <%= for rating <- @listening_session.vote_options do %>
          <div class="flex-1 flex flex-col items-center px-1">
            <div class="w-full bg-gray-600 rounded-t animate-pulse" style="height: 8px"></div>
            <span class="text-xs text-gray-400 font-medium mt-1">
              {rating}
            </span>
          </div>
        <% end %>
      </:loading>
      <:failed></:failed>
      <% distribution =
        if @track,
          do: track_vote_distribution(@track.id, report, @listening_session),
          else: session_vote_distribution(report, @listening_session) %>
      <% track_max_votes = distribution |> Enum.map(&elem(&1, 1)) |> Enum.max() %>
      <%= for {rating, votes} <- distribution do %>
        <div class="flex-1 flex flex-col items-center px-1 min-w-0">
          <div
            class="w-full rounded-t transition-all duration-300 min-w-0 relative flex items-center justify-center"
            style={"height: #{bar_height(votes, track_max_votes, 110, 15)}px; background: #{vote_option_color(rating, @listening_session.vote_options)}"}
          >
            <span class="text-sm font-medium text-white">{Integer.to_string(votes)}</span>
          </div>

          <span class="text-xs text-gray-400 font-medium mt-1">{rating}</span>
        </div>
      <% end %>
    </.async_result>
    """
  end

  @doc """
  Calculates vote distribution for a track.

  Returns list of tuples mapping each rating option to its vote count for the specified track.
  """
  @spec track_vote_distribution(String.t(), map() | nil, map()) :: [{String.t(), integer()}]
  def track_vote_distribution(_track_id, nil, session),
    do: for(rating <- session.vote_options, do: {rating, 0})

  def track_vote_distribution(track_id, report, session) do
    individual =
      report.votes
      |> Enum.filter(&(&1.track_id == track_id))
      |> Enum.group_by(& &1.value)
      |> Map.new(fn {value, votes} -> {value, length(votes)} end)

    poll =
      report.polls
      |> Enum.filter(&(&1.track_id == track_id))
      |> Enum.reduce(%{}, fn p, acc ->
        Enum.reduce(p.votes, acc, fn {rating, count}, inner ->
          Map.update(inner, rating, count, &(&1 + count))
        end)
      end)

    for rating <- session.vote_options do
      {rating, Map.get(individual, rating, 0) + Map.get(poll, rating, 0)}
    end
  end

  @doc """
  Calculates vote distribution of a whole session.

  Returns list of tuples mapping each rating option to its vote count over every vote (album and track scope) and Twitch poll of the session.
  """
  @spec session_vote_distribution(map() | nil, map()) :: [{String.t(), integer()}]
  def session_vote_distribution(nil, session),
    do: for(rating <- session.vote_options, do: {rating, 0})

  def session_vote_distribution(report, session) do
    individual = report.votes |> Enum.frequencies_by(& &1.value)

    poll =
      Enum.reduce(report.polls, %{}, fn p, acc ->
        Enum.reduce(p.votes, acc, fn {rating, count}, inner -> Map.update(inner, rating, count, &(&1 + count)) end)
      end)

    for rating <- session.vote_options do
      {rating, Map.get(individual, rating, 0) + Map.get(poll, rating, 0)}
    end
  end

  defp bar_height(votes, max_votes, container_height, min_height) do
    cond do
      votes == 0 -> min_height
      max_votes == 0 -> min_height
      true -> max(round(votes * container_height * 0.85 / max_votes), min_height)
    end
  end

  # Violet (lowest) -> pink -> orange (highest), as RGB channels
  @vote_ramp [[0x7C, 0x3A, 0xED], [0xEC, 0x48, 0x99], [0xF9, 0x73, 0x16]]

  @doc """
  Returns the hex color of a vote option bar.

  Options follow one ramp from violet (lowest) through pink to orange (highest), so the color
  encodes the rating whatever the size of the scale. Smash and pass keep green and red. Hex rather
  than a Tailwind class so OBS overlays can use it in inline styles.
  """
  @spec vote_option_color(String.t() | integer(), [String.t() | integer()]) :: String.t()
  def vote_option_color("smash", _vote_options), do: "#22c55e"
  def vote_option_color("pass", _vote_options), do: "#ef4444"

  def vote_option_color(vote_option, vote_options) do
    index = Enum.find_index(vote_options, &(to_string(&1) == to_string(vote_option))) || 0
    t = if length(vote_options) > 1, do: index / (length(vote_options) - 1), else: 1.0
    [low, mid, high] = @vote_ramp
    {from, to, u} = if t <= 0.5, do: {low, mid, t * 2}, else: {mid, high, (t - 0.5) * 2}

    "#" <>
      (Enum.zip_with(from, to, fn a, b -> round(a + (b - a) * u) end)
       |> Enum.map_join(&(&1 |> Integer.to_string(16) |> String.pad_leading(2, "0"))))
  end

  @doc """
  Renders track statistic display.

  Shows track score metric with async loading states and color-coded formatting.
  """
  @spec session_track_stat(map()) :: Phoenix.LiveView.Rendered.t()
  def session_track_stat(assigns) do
    ~H"""
    <div class="text-center">
      <p class={"text-xl font-bold text-#{@color}-300"}>
        <.async_result :let={report} assign={@report}>
          <:loading>-</:loading>
          <:failed>-</:failed>
          <%= case track_score(@track.id, report, @key) do %>
            <% none when none in [nil, "", "N/A"] -> %>
              -
            <% score -> %>
              {score}
          <% end %>
        </.async_result>
      </p>
      <p class={"text-#{@color}-400/70"}>{@legend}</p>
    </div>
    """
  end

  @doc """
  Retrieves score for a specific track.

  Returns the score value for the track from the report's track summaries, or "-" if unavailable.
  """
  @spec track_score(String.t(), map() | nil, String.t()) :: String.t() | number()
  def track_score(_track_id, nil, _), do: "-"

  def track_score(track_id, report, key) do
    case Enum.find(report.track_summaries, &(&1["track_id"] == track_id)) do
      nil -> "-"
      track_summary -> Map.get(track_summary, key, "-")
    end
  end

  attr :current_visibility, :atom, required: true
  attr :visibility_options, :list, required: true
  # compact=true renders icon-only trigger (no text, no chevron) for use in split-button layouts.
  attr :compact, :boolean, default: false

  @spec visibility_dropdown(map()) :: Phoenix.LiveView.Rendered.t()
  def visibility_dropdown(assigns) do
    ~H"""
    <div class={["relative", if(@compact, do: "h-full", else: "")]} id="visibility-dropdown" phx-hook="VisibilityDropdown">
      <!-- Selected option display / Dropdown trigger -->
      <button
        type="button"
        id="visibility-dropdown-button"
        class={[
          "text-sm flex items-center cursor-pointer",
          if(@compact,
            do: "h-full px-3 justify-center hover:bg-black/10",
            else: "w-full bg-white/10 text-white border border-white/20 px-3 py-2 justify-between"
          )
        ]}
      >
        <%= if @compact do %>
          <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
            <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 9l-7 7-7-7" />
          </svg>
        <% else %>
          <div class="flex items-center space-x-2">
            <.visibility_icon_svg visibility={@current_visibility} />
            <span>{visibility_label(@current_visibility)}</span>
          </div>
          <svg class="w-4 h-4 transition-transform" id="dropdown-chevron" fill="none" stroke="currentColor" viewBox="0 0 24 24">
            <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 9l-7 7-7-7" />
          </svg>
        <% end %>
      </button>

      <!-- Dropdown menu -->
      <div
        id="visibility-dropdown-menu"
        class={[
          "hidden absolute z-10 mt-2 bg-gray-800 text-white border border-white/20 overflow-hidden",
          if(@compact, do: "right-0 w-56", else: "w-full")
        ]}
      >
        <%= for %{value: value, label: label, description: description} <- @visibility_options do %>
          <button
            type="button"
            phx-click="update_visibility"
            phx-value-visibility={Atom.to_string(value)}
            class={[
              "w-full text-left px-4 py-3 hover:bg-white/10 transition-colors border-b border-white/10 last:border-b-0",
              if(@current_visibility == value, do: "bg-purple-600/20", else: "")
            ]}
          >
            <div class="flex items-start space-x-3">
              <div class="flex-shrink-0 mt-0.5">
                <.visibility_icon_svg visibility={value} />
              </div>
              <div class="flex-1 min-w-0">
                <div class="text-sm font-medium text-white">
                  {label}
                </div>
                <div class="text-xs text-purple-300/70 mt-1">
                  {description}
                </div>
              </div>
              <%= if @current_visibility == value do %>
                <svg class="w-5 h-5 text-purple-400 flex-shrink-0" fill="currentColor" viewBox="0 0 20 20">
                  <path
                    fill-rule="evenodd"
                    d="M16.707 5.293a1 1 0 010 1.414l-8 8a1 1 0 01-1.414 0l-4-4a1 1 0 011.414-1.414L8 12.586l7.293-7.293a1 1 0 011.414 0z"
                    clip-rule="evenodd"
                  />
                </svg>
              <% end %>
            </div>
          </button>
        <% end %>
      </div>
    </div>
    """
  end

  attr :visibility, :atom, required: true

  defp visibility_icon_svg(%{visibility: :private} = assigns) do
    ~H"""
    <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path
        stroke-linecap="round"
        stroke-linejoin="round"
        stroke-width="2"
        d="M12 15v2m-6 4h12a2 2 0 002-2v-6a2 2 0 00-2-2H6a2 2 0 00-2 2v6a2 2 0 002 2zm10-10V7a4 4 0 00-8 0v4h8z"
      />
    </svg>
    """
  end

  defp visibility_icon_svg(%{visibility: :protected} = assigns) do
    ~H"""
    <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path
        stroke-linecap="round"
        stroke-linejoin="round"
        stroke-width="2"
        d="M9 12l2 2 4-4m5.618-4.016A11.955 11.955 0 0112 2.944a11.955 11.955 0 01-8.618 3.04A12.02 12.02 0 003 9c0 5.591 3.824 10.29 9 11.622 5.176-1.332 9-6.03 9-11.622 0-1.042-.133-2.052-.382-3.016z"
      />
    </svg>
    """
  end

  defp visibility_icon_svg(%{visibility: :public} = assigns) do
    ~H"""
    <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path
        stroke-linecap="round"
        stroke-linejoin="round"
        stroke-width="2"
        d="M3.055 11H5a2 2 0 012 2v1a2 2 0 002 2 2 2 0 012 2v2.945M8 3.935V5.5A2.5 2.5 0 0010.5 8h.5a2 2 0 012 2 2 2 0 104 0 2 2 0 012-2h1.064M15 20.488V18a2 2 0 012-2h3.064M21 12a9 9 0 11-18 0 9 9 0 0118 0z"
      />
    </svg>
    """
  end

  defp visibility_label(:private), do: "Private"
  defp visibility_label(:protected), do: "Protected"
  defp visibility_label(:public), do: "Public"
end
