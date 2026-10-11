defmodule PremiereEcouteWeb.Twitch.HistoryViewLive do
  @moduledoc """
  Displays the parsed Twitch history data from an uploaded file.

  This LiveView shows the details extracted from a Twitch data export, including username, user ID, request ID, and date range information.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Twitch.History.HistoryComponents

  require Explorer.DataFrame, as: DataFrame

  alias Explorer.Series
  alias PremiereEcoute.Twitch.History
  alias PremiereEcoute.Twitch.History.Ads
  alias PremiereEcoute.Twitch.History.Commerce
  alias PremiereEcoute.Twitch.History.Community
  alias PremiereEcoute.Twitch.History.SiteHistory
  alias PremiereEcoute.Twitch.History.TimelineHelper

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    file_path = History.file_path(socket.assigns.current_scope.user.id, id)

    socket
    |> assign(:filename, id)
    |> assign(:file_path, file_path)
    |> assign(:periods, %{
      follows: "month",
      messages: "month",
      emotes: "month",
      minutes: "month",
      subscriptions: "month",
      bits: "month",
      ads: "month"
    })
    |> assign_async([:history, :follows, :messages, :emotes, :minutes, :subscriptions, :bits, :ads], fn ->
      if File.exists?(file_path) do
        {:ok,
         %{
           history: History.read(file_path),
           follows: Community.Follows.read(file_path),
           messages: SiteHistory.ChatMessages.read(file_path),
           emotes: SiteHistory.Emotes.read(file_path),
           minutes: SiteHistory.MinuteWatched.read(file_path),
           subscriptions: Commerce.Subscriptions.read(file_path),
           bits: Commerce.BitsCheered.read(file_path),
           ads: Ads.VideoAdImpression.read(file_path)
         }}
      else
        {:error, "No file"}
      end
    end)
    |> then(fn socket -> {:ok, socket} end)
  end

  @impl true
  def handle_params(_params, _url, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("change_period", %{"graph" => graph, "period" => period}, %{assigns: %{periods: periods}} = socket) do
    {:noreply, assign(socket, :periods, Map.put(periods, String.to_existing_atom(graph), period))}
  end

  attr :assign, :any, required: true
  attr :graph, :atom, required: true
  attr :title, :string, required: true
  attr :y, :string, required: true
  attr :page, :string, required: true
  attr :periods, :list, required: true
  attr :selected, :map, required: true

  # A graph of the export, with a link to its page
  defp overview(assigns) do
    ~H"""
    <.async_result :let={data} assign={@assign}>
      <.history_panel title={@title}>
        <:tool :if={data}>
          <.period_choices selected={@selected[@graph]} periods={@periods} event="change_period" graph={to_string(@graph)} />
          <.button navigate={@page} variant="outline">{gettext("Details")}</.button>
        </:tool>
        <.history_graph :if={data} id={"#{@graph}-graph"} data={graph_data(data, @selected, @graph)} y={@y} />
        <p :if={!data} class="board-soft">{gettext("Nothing in this export.")}</p>
      </.history_panel>
    </.async_result>
    """
  end

  defp period(%{start_time: from, end_time: to}), do: "#{Dates.date(from)} – #{Dates.date(to)}"

  defp graph_data(follows, %{follows: period}, :follows) do
    {groups, label} = params(period)

    follows
    |> DataFrame.group_by(groups)
    |> DataFrame.summarise(follows: Series.n_distinct(channel))
    |> DataFrame.ungroup()
    |> DataFrame.to_rows()
    |> Enum.map(fn row -> %{"date" => label.(row), "follows" => row["follows"]} end)
    |> TimelineHelper.fill_missing_periods("follows", period)
  end

  defp graph_data(messages, %{messages: period}, :messages) do
    {groups, label} = params(period)

    messages
    |> DataFrame.group_by(groups)
    |> DataFrame.summarise(messages: Series.count(body))
    |> DataFrame.ungroup()
    |> DataFrame.to_rows()
    |> Enum.map(fn row -> %{"date" => label.(row), "messages" => row["messages"]} end)
    |> TimelineHelper.fill_missing_periods("messages", period)
  end

  defp graph_data(emotes, %{emotes: period}, :emotes) do
    {groups, label} = params(period)

    emotes
    |> DataFrame.group_by(groups)
    |> DataFrame.summarise(emotes: Series.count(emote))
    |> DataFrame.ungroup()
    |> DataFrame.to_rows()
    |> Enum.map(fn row -> %{"date" => label.(row), "emotes" => row["emotes"]} end)
    |> TimelineHelper.fill_missing_periods("emotes", period)
  end

  defp graph_data(minutes, %{minutes: period}, :minutes) do
    {groups, label} = params(period)

    minutes
    |> DataFrame.group_by(groups)
    |> DataFrame.summarise(minutes: Series.sum(minutes_watched_unadjusted))
    |> DataFrame.ungroup()
    |> DataFrame.to_rows()
    |> Enum.map(fn row -> %{"date" => label.(row), "minutes" => row["minutes"]} end)
    |> TimelineHelper.fill_missing_periods("minutes", period)
  end

  defp graph_data(subscriptions, %{subscriptions: period}, :subscriptions) do
    {groups, label} = params(period)

    subscriptions
    |> DataFrame.group_by(groups)
    |> DataFrame.summarise(subscriptions: Series.count(channel_login))
    |> DataFrame.ungroup()
    |> DataFrame.to_rows()
    |> Enum.map(fn row -> %{"date" => label.(row), "subscriptions" => row["subscriptions"]} end)
    |> TimelineHelper.fill_missing_periods("subscriptions", period)
  end

  defp graph_data(ads, %{ads: period}, :ads) do
    {groups, label} = params(period)

    ads
    |> DataFrame.group_by(groups)
    |> DataFrame.summarise(impressions: Series.count(roll_type))
    |> DataFrame.ungroup()
    |> DataFrame.to_rows()
    |> Enum.map(fn row -> %{"date" => label.(row), "impressions" => row["impressions"]} end)
    |> TimelineHelper.fill_missing_periods("impressions", period)
  end

  defp graph_data(bits, %{bits: period}, :bits) do
    {groups, label} = params(period)

    bits
    |> DataFrame.group_by(groups)
    |> DataFrame.summarise(bits: Series.sum(used_total))
    |> DataFrame.ungroup()
    |> DataFrame.to_rows()
    |> Enum.map(fn row -> %{"date" => label.(row), "bits" => row["bits"]} end)
    |> TimelineHelper.fill_missing_periods("bits", period)
  end

  defp params(period) do
    case period do
      "day" ->
        {[:year, :month, :day],
         fn %{"year" => y, "month" => m, "day" => d} ->
           "#{y}-#{String.pad_leading(to_string(m), 2, "0")}-#{String.pad_leading(to_string(d), 2, "0")}"
         end}

      "week" ->
        {[:year, :week], fn %{"year" => y, "week" => w} -> "#{y}-W#{String.pad_leading(to_string(w), 2, "0")}" end}

      "month" ->
        {[:year, :month], fn %{"year" => y, "month" => m} -> "#{y}-#{String.pad_leading(to_string(m), 2, "0")}" end}

      "year" ->
        {[:year], fn %{"year" => y} -> "#{y}" end}
    end
  end
end
