defmodule PremiereEcouteWeb.Mcp.Components.Backlog.Remove do
  @moduledoc """
  Removes an item from the backlog of the streamer, and from the planning. Streamers only.
  """

  use Hermes.Server.Component, type: :tool, annotations: %{"readOnlyHint" => false, "destructiveHint" => true}

  alias PremiereEcoute.Sessions.Backlog.Services.BacklogItems
  alias PremiereEcouteWeb.Mcp.Components.Backlog

  schema do
    field :item_id, :integer, required: true, description: "ID of the item, as returned by list_backlog."
  end

  @impl true
  def execute(params, frame) do
    Backlog.reply(frame, fn user ->
      with :ok <- BacklogItems.remove(user, params.item_id), do: {:ok, %{removed: true}}
    end)
  end
end
