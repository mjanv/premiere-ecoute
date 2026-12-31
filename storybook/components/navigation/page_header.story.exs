defmodule Storybook.Components.Navigation.PageHeader do
  @moduledoc """
  Storybook for page header component.

  Displays variations of page headers with titles, subtitles, and action buttons.
  """

  use PhoenixStorybook.Story, :component

  def function, do: &PremiereEcouteWeb.Components.PageHeader.page_header/1
  def render_source, do: :function

  def variations do
    [
      %VariationGroup{
        id: :basic,
        variations: [
          %Variation{
            id: :title_only,
            attributes: %{
              title: "My Sessions"
            }
          },
          %Variation{
            id: :with_subtitle,
            attributes: %{
              title: "My Sessions",
              subtitle: "Manage your listening sessions and track your music discoveries"
            }
          }
        ]
      },
      %VariationGroup{
        id: :with_actions,
        variations: [
          %Variation{
            id: :single_action,
            attributes: %{
              title: "My Billboards",
              subtitle: "Manage your music billboard campaigns and collect playlist submissions"
            },
            slots: [
              """
              <:action>
                <button class="btn btn-pixel">New Billboard</button>
              </:action>
              """
            ]
          },
          %Variation{
            id: :multiple_actions,
            attributes: %{
              title: "My Library",
              subtitle: "Manage your saved playlists and discover new music"
            },
            slots: [
              """
              <:action>
                <button class="btn">Filter</button>
              </:action>
              <:action>
                <button class="btn btn-pixel">Add Playlist</button>
              </:action>
              """
            ]
          },
          %Variation{
            id: :side_actions,
            attributes: %{
              title: "My Library",
              subtitle: "Manage your saved playlists and discover new music",
              actions: "side"
            },
            slots: [
              """
              <:action>
                <button class="btn">Filter</button>
              </:action>
              <:action>
                <button class="btn btn-pixel">Add Playlist</button>
              </:action>
              """
            ]
          }
        ]
      }
    ]
  end
end
