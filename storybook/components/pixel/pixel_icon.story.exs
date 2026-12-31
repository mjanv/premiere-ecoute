defmodule Storybook.Components.Pixel.PixelIcon do
  @moduledoc """
  Storybook for the pixel icons.

  Displays every icon of the navigation and of the pixel cards.
  """

  use PhoenixStorybook.Story, :component

  def function, do: &PremiereEcouteWeb.Components.PixelIcon.pixel_icon/1
  def render_source, do: :function

  def variations do
    [
      %VariationGroup{
        id: :icons,
        variations:
          for name <-
                ~w(home sessions playlists radio podcasts votes tops agenda discography billboards festivals community heart bell more) do
            %Variation{id: String.to_atom(name), attributes: %{name: name}}
          end
      },
      %Variation{id: :large, attributes: %{name: "heart", class: "w-12 h-12"}}
    ]
  end
end
