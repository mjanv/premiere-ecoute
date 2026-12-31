defmodule Storybook.Components.Pixel.BoardRow do
  @moduledoc """
  Storybook for the boards.

  Displays the rows of a list: with a cover, without a picture, with a state, lamps and buttons.
  """

  use PhoenixStorybook.Story, :component

  def function, do: &PremiereEcouteWeb.Components.Board.board_row/1

  def imports,
    do: [
      {PremiereEcouteWeb.Components.Board, board_lamps: 1, board_tag: 1},
      {PremiereEcouteWeb.Components.StatusBadge, status_badge: 1},
      {PremiereEcouteWeb.CoreComponents, button: 1}
    ]

  def render_source, do: :function
  def template, do: ~s|<div class="pixel-page"><div class="board board-rows pixel-plum"><.psb-variation/></div></div>|

  def variations do
    [
      %Variation{id: :title, attributes: %{title: "A row with a title"}},
      %Variation{
        id: :waves,
        attributes: %{title: "Without a picture", subtitle: "The whole row is a link", cover: nil, href: "#"},
        slots: [~s|<:fact><.status_badge status={:active} /><.board_tag>Album</.board_tag></:fact>|]
      },
      %Variation{
        id: :progress,
        attributes: %{title: "How far it is", subtitle: "34 out of 60", cover: nil},
        slots: [
          ~s|<:fact><.board_lamps count={34} total={60} /></:fact>|,
          ~s|<:tool><.button variant="primary">Resume</.button></:tool>|
        ]
      }
    ]
  end
end
