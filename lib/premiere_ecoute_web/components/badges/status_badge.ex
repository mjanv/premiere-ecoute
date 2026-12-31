defmodule PremiereEcouteWeb.Components.StatusBadge do
  @moduledoc """
  The state of something: a coloured square and a word.
  """

  use Phoenix.Component
  use Gettext, backend: PremiereEcoute.Gettext

  @doc """
  Renders a status badge with consistent styling.

  ## Examples

      <.status_badge status="active" />

      <.status_badge status="warning" size="sm">
        Custom content
      </.status_badge>

      <.status_badge variant="success" size="lg">
        Completed
      </.status_badge>
  """
  @spec status_badge(map()) :: Phoenix.LiveView.Rendered.t()
  attr :status, :any,
    default: "info",
    doc: "Predefined status type"

  attr :variant, :string,
    default: nil,
    doc: "Custom variant (overrides status) - success, warning, error, info, primary, secondary"

  attr :size, :string, default: "md", values: ~w(xs sm md lg), doc: "Size variant"
  attr :class, :string, default: nil
  attr :rest, :global

  slot :inner_block, doc: "Badge content (overrides predefined status text)"

  def status_badge(assigns) do
    assigns = assign(assigns, :variant, assigns.variant || status_to_variant(assigns.status))

    ~H"""
    <span class={["board-label", "board-label-#{@variant}", size(@size), @class]} {@rest}>
      <%= if @inner_block != [] do %>
        {render_slot(@inner_block)}
      <% else %>
        {status_text(@status)}
      <% end %>
    </span>
    """
  end

  defp status_to_variant(status) do
    case to_string(status) do
      "active" -> "success"
      "preparing" -> "warning"
      "pending" -> "warning"
      status when status in ~w(success warning error info) -> status
      _ -> "secondary"
    end
  end

  defp status_text(status) do
    case to_string(status) do
      "active" -> gettext("Active")
      "preparing" -> gettext("Preparing")
      "pending" -> gettext("Pending")
      "completed" -> gettext("Completed")
      "stopped" -> gettext("Stopped")
      "cancelled" -> gettext("Cancelled")
      other -> String.capitalize(other)
    end
  end

  defp size("xs"), do: "text-sm"
  defp size("sm"), do: "text-sm"
  defp size("md"), do: "text-base"
  defp size("lg"), do: "text-lg"
end
