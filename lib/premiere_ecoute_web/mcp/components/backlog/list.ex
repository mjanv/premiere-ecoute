defmodule PremiereEcouteWeb.Mcp.Components.Backlog.List do
  @moduledoc """
  Lists the backlog of the streamer: the albums they want to listen to on stream, released or not, and the day each one is planned on. The warning no_release marks those whose release is missing. Streamers only.
  """

  use Hermes.Server.Component, type: :tool, annotations: %{"readOnlyHint" => true}

  alias PremiereEcoute.Sessions.Backlog.Services.BacklogItems
  alias PremiereEcouteWeb.Mcp.Components.Backlog

  schema do
    field :state, :string,
      description: "ready (on Spotify), coming (not on Spotify yet) or done. Without it, everything that was not listened to yet."

    field :planned_from, :string, description: "Only what is planned from this day on, such as 2027-05-14."
    field :planned_to, :string, description: "Only what is planned until this day, such as 2027-05-31."
  end

  @impl true
  def execute(params, frame) do
    Backlog.reply(frame, fn user ->
      BacklogItems.list(user, Backlog.fields(params))
    end)
  end
end
