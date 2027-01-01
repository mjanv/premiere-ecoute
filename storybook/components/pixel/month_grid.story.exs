defmodule Storybook.Components.Pixel.MonthGrid do
  @moduledoc """
  Storybook for the month of the planning.

  Displays days alone, shared by two and shared by more, and a month that is over.
  """

  use PhoenixStorybook.Story, :component

  alias PremiereEcouteWeb.Components.MonthGrid

  def function, do: &MonthGrid.month_grid/1
  def imports, do: [{PremiereEcouteWeb.Components.PixelCard, pixel_picture: 1}]
  def render_source, do: :function
  def template, do: ~s|<div class="pixel-page" style="max-width: 48rem"><.psb-variation/></div>|

  def variations do
    items = %{~D[2027-05-04] => [1], ~D[2027-05-14] => [2, 3], ~D[2027-05-21] => [4, 5, 6, 7, 8]}

    slots = [
      ~s|<:item :let={n}><span class="month-item pixel-sky"><.pixel_picture id={"month-story-\#{n}"} dot={2} /></span></:item>|
    ]

    [
      %Variation{
        id: :month,
        attributes: %{id: "month-story", month: ~D[2027-05-01], today: ~D[2027-05-12], items: items},
        slots: slots
      },
      %Variation{
        id: :empty,
        attributes: %{id: "month-story-empty", month: ~D[2027-02-01], today: ~D[2027-05-12], items: %{}},
        slots: slots
      }
    ]
  end
end
