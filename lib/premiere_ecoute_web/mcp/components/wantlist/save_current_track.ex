defmodule PremiereEcouteWeb.Mcp.Components.Wantlist.SaveCurrentTrack do
  @moduledoc "Save the track currently playing on a broadcaster's stream to the authenticated user's wantlist (streamers with a public radio only)"

  use Hermes.Server.Component, type: :tool, annotations: %{"readOnlyHint" => false, "destructiveHint" => false}

  alias Hermes.Server.Response
  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.Scope
  alias PremiereEcoute.Apis
  alias PremiereEcoute.Apis.Players.PlaybackState
  alias PremiereEcoute.Wantlists

  schema do
    field :broadcaster_twitch_id, :string, required: true, description: "Twitch user id of the streamer."
  end

  @impl true
  def execute(%{broadcaster_twitch_id: broadcaster_twitch_id}, %{assigns: %{current_user: user}} = frame) do
    with %Accounts.User{} = broadcaster <- Accounts.get_user_by_twitch_id(broadcaster_twitch_id),
         :shared <- sharing(broadcaster),
         {:ok, playback} <- Apis.cache(:spotify).get_playback_state(Scope.for_user(broadcaster), PlaybackState.default()),
         {:ok, spotify_id} <- current_track_id(playback),
         {:ok, _item} <- Wantlists.impl().add_radio_track(user.id, spotify_id) do
      {:reply, Response.text(Response.tool(), "Track saved to wantlist."), frame}
    else
      nil -> {:reply, Response.error(Response.tool(), "Broadcaster not found."), frame}
      :private -> {:reply, Response.error(Response.tool(), "This user does not share what they are listening to."), frame}
      :no_track -> {:reply, Response.error(Response.tool(), "No track currently playing."), frame}
      {:error, _} -> {:reply, Response.error(Response.tool(), "Track could not be saved."), frame}
    end
  end

  # Any account may have Spotify connected: only a streamer publishes what they play, unless they
  # made their radio private. Unsaved preferences are nil here, and a radio is public by default.
  defp sharing(%Accounts.User{profile: %{radio_settings: %{visibility: :private}}}), do: :private
  defp sharing(%Accounts.User{role: role}) when role in [:streamer, :admin], do: :shared
  defp sharing(_broadcaster), do: :private

  defp current_track_id(%PlaybackState{item: %{uri: "spotify:track:" <> id}}), do: {:ok, id}
  defp current_track_id(_), do: :no_track
end
