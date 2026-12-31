defmodule PremiereEcouteWeb.Components.Navigation.KofiLink do
  @moduledoc """
  Link of the header to the Ko-fi page of the project.
  """

  use Phoenix.Component
  use Gettext, backend: PremiereEcoute.Gettext

  @doc """
  Renders the link, or nothing while `KOFI_USERNAME` is not configured.
  """
  @spec kofi_link(map()) :: Phoenix.LiveView.Rendered.t()
  attr :class, :string, default: "text-gray-400 hover:text-white transition-colors"

  def kofi_link(assigns) do
    assigns = assign(assigns, :username, Application.get_env(:premiere_ecoute, :kofi_username))

    ~H"""
    <a
      :if={@username}
      id="kofi-link"
      href={"https://ko-fi.com/#{@username}"}
      target="_blank"
      rel="noopener noreferrer"
      class={@class}
      title={gettext("Support us on Ko-fi")}
      aria-label={gettext("Support us on Ko-fi")}
    >
      <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24" aria-hidden="true">
        <path
          stroke-linecap="round"
          stroke-linejoin="round"
          d="M4 8h12v7a4 4 0 01-4 4H8a4 4 0 01-4-4V8zm12 1h1.5a2.5 2.5 0 010 5H16M8 2v3m4-3v3"
        />
      </svg>
    </a>
    """
  end
end
