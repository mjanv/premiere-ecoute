defmodule PremiereEcouteWeb.Components.PreviewPlayer do
  @moduledoc """
  Player of the 30 s previews of an album, at the bottom of the window: the track, the one before or after, and stop.

  Hidden until something plays. Driven in the browser by `assets/js/wrapped/player.js`, from a hook whose element holds this component and ignores updates. The LiveView answers to its `listen` event with the tracks to play.
  """

  use Phoenix.Component
  use Gettext, backend: PremiereEcoute.Gettext

  import PremiereEcouteWeb.CoreComponents, only: [icon: 1]

  @doc """
  Renders the player.

  ## Examples

      <.preview_player />
  """
  @spec preview_player(map()) :: Phoenix.LiveView.Rendered.t()
  def preview_player(assigns) do
    ~H"""
    <div class="preview-player" data-player hidden>
      <b data-number></b>
      <p aria-live="polite">
        <strong data-title></strong>
        <span data-artist></span>
      </p>
      <button type="button" data-skip="-1" aria-label={gettext("Previous track")} title={gettext("Previous track")}>
        <.icon name="hero-backward-solid" class="size-5" />
      </button>
      <button type="button" data-skip="1" aria-label={gettext("Next track")} title={gettext("Next track")}>
        <.icon name="hero-forward-solid" class="size-5" />
      </button>
      <button type="button" data-stop aria-label={gettext("Stop")} title={gettext("Stop")}>
        <.icon name="hero-stop-solid" class="size-5" />
      </button>
    </div>
    """
  end
end
