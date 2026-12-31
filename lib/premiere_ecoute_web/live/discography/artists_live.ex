defmodule PremiereEcouteWeb.Discography.ArtistsLive do
  @moduledoc """
  Artists catalog page — lists all artists in the discography.
  """

  use PremiereEcouteWeb, :live_view

  alias PremiereEcoute.Discography
  alias PremiereEcoute.Discography.Artist

  @impl true
  def mount(_params, _session, socket) do
    artists = Discography.list_artists()
    covers = Discography.artist_covers(Enum.map(artists, & &1.id))

    {:ok, assign(socket, artists: artists, artist_covers: covers)}
  end

  @impl true
  def handle_params(_params, _url, socket), do: {:noreply, socket}
end
