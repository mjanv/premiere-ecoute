defmodule PremiereEcouteWeb.Schemas.CollectionSession do
  @moduledoc false

  require OpenApiSpex

  OpenApiSpex.schema(%{
    title: "CollectionSession",
    type: :object,
    properties: %{
      id: %OpenApiSpex.Schema{type: :integer},
      name: %OpenApiSpex.Schema{type: :string, nullable: true, description: "Name given by the streamer"},
      status: %OpenApiSpex.Schema{type: :string, enum: ["pending", "active", "completed"]},
      current_index: %OpenApiSpex.Schema{type: :integer},
      kept_count: %OpenApiSpex.Schema{type: :integer},
      rejected_count: %OpenApiSpex.Schema{type: :integer},
      skipped_count: %OpenApiSpex.Schema{type: :integer}
    }
  })
end
