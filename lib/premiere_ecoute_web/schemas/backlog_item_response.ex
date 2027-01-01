defmodule PremiereEcouteWeb.Schemas.BacklogItemResponse do
  @moduledoc false

  require OpenApiSpex

  alias PremiereEcouteWeb.Schemas

  OpenApiSpex.schema(%{
    title: "BacklogItemResponse",
    type: :object,
    properties: %{
      item: Schemas.BacklogItem
    }
  })
end
