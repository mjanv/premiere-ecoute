defmodule Storybook.Components.Pixel.PixelTube do
  @moduledoc """
  Storybook for the pixel tube.

  Displays the tall card of a past session with a whole score, a decimal one and none.
  """

  use PhoenixStorybook.Story, :component

  def function, do: &PremiereEcouteWeb.Components.PixelCard.pixel_tube/1
  def render_source, do: :function
  def template, do: ~s|<div style="width: 5.5rem; height: 38rem; display: grid"><.psb-variation/></div>|

  def variations do
    [
      %Variation{id: :whole, attributes: %{title: "Kind of Blue", palette: "sky", score: "10", href: "#"}},
      %Variation{id: :decimal, attributes: %{title: "Trying Times", palette: "leaf", score: "8.5", href: "#"}},
      %Variation{id: :no_score, attributes: %{title: "A title that is too long for its tube", palette: "coral", href: "#"}}
    ]
  end
end
