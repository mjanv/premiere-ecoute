defmodule PremiereEcouteWeb.Podcasts.Components do
  @moduledoc """
  Shared podcast UI components.
  """

  use PremiereEcouteWeb, :html

  @doc """
  A custom HTML5 audio player (play/pause, seekable progress bar, time) driven by the
  `AudioPlayer` JS hook. `src` is the audio enclosure URL; `id` must be unique on the page.
  """
  attr :id, :string, required: true
  attr :src, :string, required: true
  attr :duration, :integer, default: nil, doc: "in seconds, shown before the audio is loaded"

  @spec audio_player(map()) :: Phoenix.LiveView.Rendered.t()
  def audio_player(assigns) do
    ~H"""
    <div
      id={@id}
      phx-hook="AudioPlayer"
      class="board flex items-center gap-3 p-3"
    >
      <%!-- Each request of the audio counts as a download: nothing is loaded before the listener asks --%>
      <audio data-role="audio" preload="none" src={@src}></audio>

      <button
        type="button"
        data-role="toggle"
        class="btn btn-primary btn-square flex-shrink-0"
        aria-label="Play / pause"
      >
        <svg data-role="icon-play" class="w-5 h-5 ml-0.5" fill="currentColor" viewBox="0 0 20 20">
          <path d="M6 4l10 6-10 6V4z" />
        </svg>
        <svg data-role="icon-pause" class="w-5 h-5 hidden" fill="currentColor" viewBox="0 0 20 20">
          <path d="M6 4h3v12H6V4zm5 0h3v12h-3V4z" />
        </svg>
      </button>

      <div class="flex-1 min-w-0">
        <div data-role="bar" class="h-2 bg-white/10 cursor-pointer overflow-hidden">
          <div data-role="progress" class="h-full w-0 bg-purple-500"></div>
        </div>
        <div class="mt-1 flex justify-between text-xs text-gray-400 tabular-nums">
          <span data-role="current">0:00</span>
          <span data-role="duration">{PremiereEcouteCore.Duration.timer((@duration || 0) * 1000)}</span>
        </div>
      </div>
    </div>
    """
  end
end
