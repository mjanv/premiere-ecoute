defmodule Storybook.Components.Pixel.PixelCard do
  @moduledoc """
  Storybook for the pixel card.

  Displays the sizes and palettes of the card, with a picture, waves and lamps.
  """

  use PhoenixStorybook.Story, :component

  alias PremiereEcouteWeb.Components.PixelCard

  def function, do: &PixelCard.pixel_card/1
  def imports, do: [{PixelCard, pixel_caption: 1, lamp_ball: 1}]
  def render_source, do: :function
  def template, do: ~s|<div style="width: 22rem; height: 26rem; display: grid"><.psb-variation/></div>|

  def variations do
    [
      %VariationGroup{
        id: :palettes,
        description: "The title takes the ink of the palette",
        variations:
          for palette <- ~w(plum lilac mint moss amber rose sand sky leaf coral) do
            %Variation{
              id: String.to_atom(palette),
              attributes: %{title: palette, palette: palette},
              slots: [~s|<.pixel_caption title="Greatest Hits" subtitle="The Police" href="#" />|]
            }
          end
      },
      %Variation{
        id: :large,
        description: "The first card of a page",
        attributes: %{title: "Hello", palette: "plum", size: "lg"}
      },
      %Variation{
        id: :lamps,
        description: "Lamps in place of the picture",
        attributes: %{title: "2026", palette: "lilac"},
        slots: [~s|<:picture><.lamp_ball id="story-ball" count={108} /></:picture>|]
      }
    ]
  end
end
