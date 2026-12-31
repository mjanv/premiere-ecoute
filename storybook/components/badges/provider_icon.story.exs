defmodule Storybook.Components.Badges.ProviderIcon do
  @moduledoc """
  Storybook for the logos of the services the pages link to.
  """

  use PhoenixStorybook.Story, :component

  def function, do: &PremiereEcouteWeb.Components.ProviderIcon.provider_icon/1
  def render_source, do: :function

  def variations do
    for provider <- [:spotify, :deezer, :tidal, :youtube_music, :genius, :wikipedia] do
      %Variation{id: provider, attributes: %{provider: provider, class: "w-8 h-8"}}
    end
  end
end
