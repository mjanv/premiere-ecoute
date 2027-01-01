defmodule PremiereEcouteWeb.Sessions.Components.ReplaySlots do
  @moduledoc """
  The replays of a session in the My Sessions list.

  A button of the session opens them in a modal. One row per configured replay: its status, the video when it is
  found, and the actions that apply to its status. A replay can be linked by hand with an inline form.
  """

  use PremiereEcouteWeb, :html

  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.Services.ReplayVideo

  attr :session, ListeningSession, required: true

  @doc """
  Renders the state of the replays of a session, if it has any: how many are missing, or that they are all settled.
  It is a button that opens them.
  """
  @spec replays_button(map()) :: Phoenix.LiveView.Rendered.t()
  def replays_button(assigns) do
    assigns =
      assign(assigns,
        missing: ReplayVideo.missing_count(assigns.session),
        attention: ReplayVideo.attention_count(assigns.session)
      )

    ~H"""
    <.button
      :if={ReplayVideo.slots(@session) != []}
      type="button"
      variant="ghost"
      size="sm"
      class="relative z-[1]"
      phx-click={show_modal(modal_id(@session))}
      aria-haspopup="dialog"
    >
      <.status_badge variant={replays_variant(@missing, @attention)}>
        {if @missing > 0,
          do: ngettext("%{count} replay missing", "%{count} replays missing", @missing),
          else: gettext("Replays")}
      </.status_badge>
    </.button>
    """
  end

  attr :session, ListeningSession, required: true
  attr :title, :string, required: true, doc: "title of the session"
  attr :pasting, :string, default: nil, doc: "id of the replay whose link form is open"
  attr :error, :string, default: nil, doc: "error of the link form"
  attr :checking, :list, default: [], doc: "ids of the replays being checked now"

  @doc "Renders the modal with the replays of a session, hidden until `replays_button/1` opens it."
  @spec replay_slots(map()) :: Phoenix.LiveView.Rendered.t()
  def replay_slots(assigns) do
    assigns = assign(assigns, :slots, ReplayVideo.slots(assigns.session))

    ~H"""
    <.modal :if={@slots != []} id={modal_id(@session)} size="xl">
      <:header>{gettext("Replays")} · {@title}</:header>
      <div id={"replays-#{@session.id}"} class="space-y-3">
        <div :for={slot <- @slots} id={"replay-#{@session.id}-#{slot["replay_id"]}"} class="space-y-2">
          <% status = ReplayVideo.status(slot) %>
          <div class="flex flex-wrap items-center gap-x-3 gap-y-1">
            <.status_badge variant={badge(status).variant} size="sm">
              {badge(status).text}
            </.status_badge>
            <span class="font-semibold">{slot["label"]}</span>
            <span :if={badge(status).detail} class="board-soft text-sm">{badge(status).detail}</span>
            <a
              :if={slot["url"]}
              href={slot["url"]}
              target="_blank"
              rel="noopener"
              class="text-sm text-purple-300 hover:text-purple-200 truncate"
            >
              {title(slot)}
            </a>
            <span :if={slot["title"] && source(slot)} class="board-soft text-sm">{source(slot)}</span>
            <div class="ml-auto flex items-center gap-1">
              <.button
                :for={{action, label} <- actions(status)}
                type="button"
                variant="ghost"
                size="xs"
                phx-click="replay_action"
                phx-value-action={action}
                phx-value-session_id={@session.id}
                phx-value-replay_id={slot["replay_id"]}
                disabled={action == "check" and slot["replay_id"] in @checking}
              >
                {if action == "check" and slot["replay_id"] in @checking, do: gettext("Checking..."), else: label}
              </.button>
            </div>
          </div>

          <form :if={@pasting == slot["replay_id"]} phx-submit="attach_replay" class="flex flex-wrap items-center gap-2">
            <input type="hidden" name="session_id" value={@session.id} />
            <input type="hidden" name="replay_id" value={slot["replay_id"]} />
            <input
              type="url"
              name="url"
              required
              placeholder="https://www.youtube.com/watch?v=..."
              class="input input-sm flex-1 min-w-0"
            />
            <.button type="submit" variant="primary" size="xs">{gettext("Link")}</.button>
            <.button
              type="button"
              variant="ghost"
              size="xs"
              phx-click="replay_action"
              phx-value-action="cancel"
              phx-value-session_id={@session.id}
              phx-value-replay_id={slot["replay_id"]}
            >
              {gettext("Cancel")}
            </.button>
          </form>
          <p :if={@pasting == slot["replay_id"] && @error} class="text-xs text-red-400">{@error}</p>
        </div>
      </div>
    </.modal>
    """
  end

  defp modal_id(session), do: "replays-modal-#{session.id}"

  defp replays_variant(0, _attention), do: "success"
  defp replays_variant(_missing, 0), do: "info"
  defp replays_variant(_missing, _attention), do: "warning"

  defp badge("found"), do: %{variant: "success", text: gettext("Found"), detail: nil}

  defp badge("pending"), do: %{variant: "info", text: gettext("Missing"), detail: nil}

  defp badge("exhausted"),
    do: %{
      variant: "warning",
      text: gettext("Missing"),
      detail: gettext("not found after all checks")
    }

  defp badge("rejected"),
    do: %{variant: "warning", text: gettext("Missing"), detail: gettext("match rejected")}

  defp badge("skipped"), do: %{variant: "secondary", text: gettext("Skipped"), detail: nil}

  defp actions("found"), do: [{"unmark", gettext("Unmark")}]
  defp actions("pending"), do: [{"check", gettext("Check now")}, {"paste", gettext("Link")}, {"skip", gettext("Skip")}]
  defp actions("exhausted"), do: [{"retry", gettext("Retry")}, {"paste", gettext("Link")}, {"skip", gettext("Skip")}]
  defp actions("rejected"), do: [{"paste", gettext("Link")}, {"skip", gettext("Skip")}]
  defp actions("skipped"), do: [{"unskip", gettext("Unskip")}]

  defp title(%{"title" => title}) when is_binary(title) and title != "", do: title
  defp title(slot), do: source(slot)

  defp source(%{"channel_title" => title}) when is_binary(title) and title != "", do: title

  defp source(%{"url" => url}) do
    case URI.parse(url) do
      %URI{host: host} when is_binary(host) -> String.replace_prefix(host, "www.", "")
      _ -> url
    end
  end
end
