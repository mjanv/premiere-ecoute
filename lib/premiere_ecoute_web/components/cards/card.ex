defmodule PremiereEcouteWeb.Components.Card do
  @moduledoc """
  Card components for consistent container styling.
  """

  use Phoenix.Component

  @doc """
  Renders a card container with consistent styling.

  ## Examples

      <.card>
        <p>Card content goes here</p>
      </.card>

      <.card variant="primary" class="mb-4">
        <h3>Primary card with custom margin</h3>
      </.card>
  """
  @spec card(map()) :: Phoenix.LiveView.Rendered.t()
  attr :variant, :string, default: "default", values: ~w(default primary success warning danger)
  attr :class, :string, default: nil
  attr :rest, :global

  slot :inner_block, required: true

  def card(assigns) do
    ~H"""
    <div class={["board", variant_classes(@variant), @class]} {@rest}>
      {render_slot(@inner_block)}
    </div>
    """
  end

  defp variant_classes("default"), do: nil
  defp variant_classes("primary"), do: "border-l-8 border-primary"
  defp variant_classes("success"), do: "border-l-8 border-[var(--board-on)]"
  defp variant_classes("warning"), do: "border-l-8 border-[var(--board-wait)]"
  defp variant_classes("danger"), do: "border-l-8 border-[var(--board-alert)]"
end
