defmodule PremiereEcouteWeb.Components.Navigation.KofiLink do
  @moduledoc """
  Button of the header to the Ko-fi page of the project.
  """

  use Phoenix.Component

  import PremiereEcouteWeb.Components.PixelIcon, only: [pixel_icon: 1]
  import PremiereEcouteWeb.CoreComponents, only: [button: 1]

  @doc """
  Renders the button, only its cup on a small screen, or nothing while `KOFI_USERNAME` is not configured.
  """
  @spec kofi_link(map()) :: Phoenix.LiveView.Rendered.t()
  def kofi_link(assigns) do
    assigns = assign(assigns, :username, Application.get_env(:premiere_ecoute, :kofi_username))

    ~H"""
    <.button
      :if={@username}
      id="kofi-link"
      href={"https://ko-fi.com/#{@username}"}
      target="_blank"
      rel="noopener noreferrer"
      variant="pixel"
      size="sm"
      class="header-coffee"
      aria-label="Buy me a coffee"
    >
      <.pixel_icon name="cup" class="w-[18px] h-[18px]" />
      <span class="max-lg:hidden">Buy me a coffee</span>
    </.button>
    """
  end
end
