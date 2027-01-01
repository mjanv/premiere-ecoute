defmodule PremiereEcouteWeb.Mcp.Components.Backlog.Add do
  @moduledoc """
  Adds an album to the backlog of the streamer, and plans it on a day if one is given. For an album on Spotify, give spotify_album. For one that is not released yet, give its artist, its title and its release, as far as they are known. Warnings in the answer never prevent it from being added: no_release means that the release is missing, so look for it again in your source and give it with update_backlog_item, or tell the streamer that it is not known. Streamers only.
  """

  use Hermes.Server.Component, type: :tool, annotations: %{"readOnlyHint" => false, "destructiveHint" => false}

  alias PremiereEcoute.Sessions.Backlog.Services.BacklogItems
  alias PremiereEcouteWeb.Mcp.Components.Backlog

  schema do
    field :spotify_album, :string,
      description: "Spotify ID or link of a released album. The IDs of search_albums are not Spotify IDs and do not work here."

    field :artist, :string, description: "Artist of an album that is not on Spotify yet."
    field :title, :string, description: "Title of an album that is not on Spotify yet, if it is known."

    field :release, :string,
      description:
        "Release of an album that is not on Spotify yet, as precisely as it was announced and no more: 2027-05-14, 2027-05, 2027-Q2 or 2027. When the album comes from an article or a page, read its full text, headings included, since a summary often drops the dates. Leave it out only when the source gives none."

    field :release_estimated, :boolean, description: "Whether the day given in release is only an estimate."
    field :planned_on, :string, description: "Day to listen to it on stream, such as 2027-05-14."
  end

  @impl true
  def execute(params, frame) do
    Backlog.reply(frame, fn user ->
      with {:ok, item} <- BacklogItems.add(user, Backlog.fields(params)), do: {:ok, %{item: item}}
    end)
  end
end
