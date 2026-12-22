defmodule PremiereEcoute.Events.WrappedViewed do
  @moduledoc """
  Event - A viewer opened their Wrapped. `id` is the user id, `render` the render it was played with.
  """

  @type t :: %__MODULE__{id: integer() | nil, year: integer() | nil, render: String.t() | nil}

  use PremiereEcouteCore.Event, fields: [:year, :render]
end

defmodule PremiereEcoute.Events.WrappedShared do
  @moduledoc """
  Event - A viewer shared their Wrapped. `id` is the user id, `render` the render it was played with.
  """

  @type t :: %__MODULE__{id: integer() | nil, year: integer() | nil, render: String.t() | nil}

  use PremiereEcouteCore.Event, fields: [:year, :render]
end

defmodule PremiereEcoute.Events.WrappedCardSeen do
  @moduledoc """
  Event - A card of a Wrapped came up on the screen of the user `id`.

  `play` groups the cards of one play, `kind` is `"viewer"` or `"streamer"` (then `streamer_id` is whose retrospective it is), `card` the type of the card, `position` its place from 1 among `total` cards.
  """

  @type t :: %__MODULE__{
          id: integer() | nil,
          play: String.t() | nil,
          kind: String.t() | nil,
          year: integer() | nil,
          render: String.t() | nil,
          card: String.t() | nil,
          position: pos_integer() | nil,
          total: pos_integer() | nil,
          streamer_id: integer() | nil
        }

  use PremiereEcouteCore.Event, fields: [:play, :kind, :year, :render, :card, :position, :total, :streamer_id]
end
