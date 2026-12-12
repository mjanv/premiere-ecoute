defmodule PremiereEcoute.Events.SaleCreated do
  @moduledoc """
  Event - Sale added to the agenda. `sale` is a snapshot of the sale at creation.
  """

  @type t :: %__MODULE__{id: integer() | nil, user_id: integer() | nil, sale: map() | nil}

  use PremiereEcouteCore.Event, fields: [:user_id, :sale]
end

defmodule PremiereEcoute.Events.SaleUpdated do
  @moduledoc """
  Event - Sale edited by its creator. `changes` maps each changed field to `[old, new]`; list fields carry the whole list.
  """

  @type t :: %__MODULE__{id: integer() | nil, user_id: integer() | nil, changes: map() | nil}

  use PremiereEcouteCore.Event, fields: [:user_id, :changes]
end

defmodule PremiereEcoute.Events.SaleDeleted do
  @moduledoc """
  Event - Sale soft-deleted by its creator.
  """

  @type t :: %__MODULE__{id: integer() | nil, user_id: integer() | nil}

  use PremiereEcouteCore.Event, fields: [:user_id]
end

defmodule PremiereEcoute.Events.SaleReverted do
  @moduledoc """
  Event - Creator undid an earlier event of the sale. `event_id` is the store id of the undone event.
  """

  @type t :: %__MODULE__{id: integer() | nil, user_id: integer() | nil, event_id: String.t() | nil}

  use PremiereEcouteCore.Event, fields: [:user_id, :event_id]
end
