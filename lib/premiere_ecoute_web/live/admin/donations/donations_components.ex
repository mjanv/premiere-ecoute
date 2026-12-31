defmodule PremiereEcouteWeb.Admin.Donations.DonationsComponents do
  @moduledoc """
  Shared function components for the admin donations LiveViews.
  """

  use Phoenix.Component
  use Gettext, backend: PremiereEcoute.Gettext

  import PremiereEcouteWeb.Components.Board, only: [board_tag: 1]
  import PremiereEcouteWeb.CoreComponents, only: [button: 1]

  alias PremiereEcouteWeb.Dates

  @doc """
  Renders a table of donations.

  The LiveView handles the `delete_donation` event, which revokes a donation.
  """
  @spec donations_table(map()) :: Phoenix.LiveView.Rendered.t()
  attr :donations, :list, required: true
  attr :show_goal, :boolean, default: false, doc: "whether to show the goal of each donation, which must be preloaded"

  def donations_table(assigns) do
    ~H"""
    <div class="board">
      <div class="px-6 py-4 border-b border-gray-700">
        <div>
          <h2 class="board-title mb-0">{gettext("Donations")}</h2>
          <p class="text-gray-400">{gettext("Total donations: ")}<span class="font-medium">{length(@donations)}</span></p>
        </div>
      </div>

      <div class="overflow-x-auto">
        <table class="min-w-full divide-y divide-gray-700">
          <thead>
            <tr>
              <th class="px-6 py-3 text-left text-xs font-medium text-gray-300 uppercase tracking-wider">
                {gettext("Donor")}
              </th>
              <th class="px-6 py-3 text-left text-xs font-medium text-gray-300 uppercase tracking-wider">
                {gettext("Amount")}
              </th>
              <th class="px-6 py-3 text-left text-xs font-medium text-gray-300 uppercase tracking-wider">
                {gettext("Provider")}
              </th>
              <th :if={@show_goal} class="px-6 py-3 text-left text-xs font-medium text-gray-300 uppercase tracking-wider">
                {gettext("Goal")}
              </th>
              <th class="px-6 py-3 text-left text-xs font-medium text-gray-300 uppercase tracking-wider">
                {gettext("Status")}
              </th>
              <th class="px-6 py-3 text-left text-xs font-medium text-gray-300 uppercase tracking-wider">
                {gettext("Date")}
              </th>
              <th class="px-6 py-3 text-left text-xs font-medium text-gray-300 uppercase tracking-wider">
                {gettext("Actions")}
              </th>
            </tr>
          </thead>
          <tbody class="divide-y divide-gray-700">
            <%= if Enum.empty?(@donations) do %>
              <tr>
                <td colspan={if @show_goal, do: 7, else: 6} class="px-6 py-8 text-center text-gray-400">
                  {gettext("No donations received yet")}
                </td>
              </tr>
            <% else %>
              <%= for donation <- @donations do %>
                <tr id={"donation-#{donation.id}"} class="hover:bg-white/5">
                  <td class="px-6 py-4 whitespace-nowrap">
                    <div class="text-sm font-medium text-white">
                      {donation.donor_name || gettext("Anonymous")}
                    </div>
                  </td>
                  <td class="px-6 py-4 whitespace-nowrap text-sm text-white font-semibold">
                    {Decimal.to_string(donation.amount)} {donation.currency}
                  </td>
                  <td class="px-6 py-4 whitespace-nowrap text-sm text-gray-300">
                    <.board_tag palette={provider_palette(donation.provider)}>{provider_name(donation.provider)}</.board_tag>
                  </td>
                  <td :if={@show_goal} class="px-6 py-4 whitespace-nowrap text-sm text-gray-300">
                    <.link
                      :if={donation.goal}
                      navigate={"/admin/donations/goals/#{donation.goal.id}"}
                      class="font-bold text-white hover:text-purple-400"
                    >
                      {donation.goal.title}
                    </.link>
                    <span :if={is_nil(donation.goal)}>—</span>
                  </td>
                  <td class="px-6 py-4 whitespace-nowrap">
                    <span class={[
                      "board-label",
                      case donation.status do
                        :created -> "board-label-info"
                        :refunded -> "board-label-error"
                      end
                    ]}>
                      {String.capitalize(to_string(donation.status))}
                    </span>
                  </td>
                  <td class="px-6 py-4 whitespace-nowrap text-sm text-gray-300">
                    {Dates.strftime(donation.created_at, "%b %d, %Y")}
                  </td>
                  <td class="px-6 py-4 whitespace-nowrap text-sm font-medium">
                    <.button
                      phx-click="delete_donation"
                      phx-value-donation_id={donation.id}
                      data-confirm={gettext("Are you sure you want to revoke this donation?")}
                      variant="danger"
                      size="sm"
                    >
                      <svg class="w-4 h-4 mr-1" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          stroke-width="2"
                          d="M19 7l-.867 12.142A2 2 0 0116.138 21H7.862a2 2 0 01-1.995-1.858L5 7m5 4v6m4-6v6m1-10V4a1 1 0 00-1-1h-4a1 1 0 00-1 1v3M4 7h16"
                        />
                      </svg>
                      {gettext("Revoke")}
                    </.button>
                  </td>
                </tr>
              <% end %>
            <% end %>
          </tbody>
        </table>
      </div>
    </div>
    """
  end

  defp provider_name(:buymeacoffee), do: "Buy Me a Coffee"
  defp provider_name(:kofi), do: "Ko-fi"

  defp provider_palette(:buymeacoffee), do: "amber"
  defp provider_palette(:kofi), do: "sky"
end
