defmodule PremiereEcouteWeb.Schemas.BacklogItemRequest do
  @moduledoc false

  require OpenApiSpex

  alias OpenApiSpex.Schema

  OpenApiSpex.schema(%{
    title: "BacklogItemRequest",
    type: :object,
    properties: %{
      spotify_album: %Schema{type: :string, description: "Spotify ID or link of a released album"},
      artist: %Schema{type: :string, description: "Required for an album that is not on Spotify yet"},
      title: %Schema{type: :string, nullable: true},
      release: %Schema{
        type: :string,
        nullable: true,
        description: "`2027-05-14`, `2027-05`, `2027-Q2`, `2027`, or null when unknown"
      },
      release_estimated: %Schema{type: :boolean},
      planned_on: %Schema{type: :string, format: :date, nullable: true, description: "Null takes it off the planning"}
    }
  })
end
