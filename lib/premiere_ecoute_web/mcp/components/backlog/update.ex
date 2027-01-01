defmodule PremiereEcouteWeb.Mcp.Components.Backlog.Update do
  @moduledoc """
  Changes an item of the backlog. This is also how to plan it on a day, move it to another, or take it off the planning. Fields left out stay as they are, and an empty text clears a value. Streamers only.
  """

  use Hermes.Server.Component, type: :tool, annotations: %{"readOnlyHint" => false, "destructiveHint" => false}

  alias PremiereEcoute.Sessions.Backlog.Services.BacklogItems
  alias PremiereEcouteWeb.Mcp.Components.Backlog

  schema do
    field :item_id, :integer, required: true, description: "ID of the item, as returned by list_backlog."

    field :planned_on, :string,
      description: "Day to listen to it on stream, such as 2027-05-14. Empty to take it off the planning."

    field :spotify_album, :string, description: "Spotify ID or link of its album, once it is released."

    field :artist, :string, description: "Artist."
    field :title, :string, description: "Title. Empty when it is not known."

    field :release, :string,
      description:
        "What is known of the release, as precisely as it was announced and no more: 2027-05-14, 2027-05, 2027-Q2 or 2027. Empty when it is unknown. Not needed for an album on Spotify."

    field :release_estimated, :boolean, description: "Whether the day given in release is only an estimate."
  end

  @impl true
  def execute(params, frame) do
    Backlog.reply(frame, fn user ->
      with {:ok, item} <- BacklogItems.update(user, params.item_id, Backlog.fields(params)), do: {:ok, %{item: item}}
    end)
  end
end
