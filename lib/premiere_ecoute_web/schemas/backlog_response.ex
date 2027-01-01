defmodule PremiereEcouteWeb.Schemas.BacklogResponse do
  @moduledoc false

  require OpenApiSpex

  alias OpenApiSpex.Schema
  alias PremiereEcouteWeb.Schemas

  OpenApiSpex.schema(%{
    title: "BacklogResponse",
    type: :object,
    properties: %{
      items: %Schema{type: :array, items: Schemas.BacklogItem},
      total: %Schema{type: :integer, description: "How many there are, 50 at most being returned"}
    }
  })
end
