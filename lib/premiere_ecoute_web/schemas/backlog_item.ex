defmodule PremiereEcouteWeb.Schemas.BacklogItem do
  @moduledoc false

  require OpenApiSpex

  alias OpenApiSpex.Schema

  OpenApiSpex.schema(%{
    title: "BacklogItem",
    type: :object,
    properties: %{
      id: %Schema{type: :integer},
      title: %Schema{type: :string, nullable: true, description: "Null when only the artist is known"},
      artist: %Schema{type: :string},
      spotify_album_id: %Schema{type: :string, nullable: true},
      cover_url: %Schema{type: :string, nullable: true},
      state: %Schema{type: :string, enum: ["ready", "coming", "done"]},
      release: %Schema{
        type: :string,
        nullable: true,
        description: "`2027-05-14`, `2027-05`, `2027-Q2`, `2027`, or null when unknown"
      },
      release_estimated: %Schema{type: :boolean, description: "Whether the day of the release is an estimate"},
      planned_on: %Schema{type: :string, format: :date, nullable: true},
      suggested_by: %Schema{type: :string, nullable: true, description: "Viewer who suggested it"},
      session_id: %Schema{type: :integer, nullable: true, description: "Session it was listened to in, once done"},
      warnings: %Schema{
        type: :array,
        description:
          "What may go wrong on the planned day, or `no_release` when the release of an album to come is missing. They never prevent a change.",
        items: %Schema{type: :string, enum: ["before_release", "unconfirmed_release", "to_find", "not_streamed", "no_release"]}
      }
    }
  })
end
