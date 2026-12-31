defmodule PremiereEcouteWeb.Admin.Donations.DonationsComponents do
  @moduledoc """
  Shared function components for the admin donations LiveViews.
  """

  use Phoenix.Component
  use Gettext, backend: PremiereEcoute.Gettext

  @doc """
  Renders a table of donations.

  The LiveView handles the `delete_donation` event, which revokes a donation.
  """
  @spec donations_table(map()) :: Phoenix.LiveView.Rendered.t()
  attr :donations, :list, required: true
  attr :show_goal, :boolean, default: false, doc: "whether to show the goal of each donation, which must be preloaded"

  def donations_table(assigns) do
    ~H"""
    <div class="bg-gray-800 rounded-lg shadow">
      <div class="px-6 py-4 border-b border-gray-700">
        <div>
          <h2 class="text-xl font-semibold text-white">{gettext("Donations")}</h2>
          <p class="text-gray-400">{gettext("Total donations: ")}<span class="font-medium">{length(@donations)}</span></p>
        </div>
      </div>

      <div class="overflow-x-auto">
        <table class="min-w-full divide-y divide-gray-700">
          <thead class="bg-gray-700">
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
          <tbody class="bg-gray-800 divide-y divide-gray-700">
            <%= if Enum.empty?(@donations) do %>
              <tr>
                <td colspan={if @show_goal, do: 7, else: 6} class="px-6 py-8 text-center text-gray-400">
                  {gettext("No donations received yet")}
                </td>
              </tr>
            <% else %>
              <%= for donation <- @donations do %>
                <tr id={"donation-#{donation.id}"} class="hover:bg-gray-700">
                  <td class="px-6 py-4 whitespace-nowrap">
                    <div class="text-sm font-medium text-white">
                      {donation.donor_name || gettext("Anonymous")}
                    </div>
                  </td>
                  <td class="px-6 py-4 whitespace-nowrap text-sm text-white font-semibold">
                    {Decimal.to_string(donation.amount)} {donation.currency}
                  </td>
                  <td class="px-6 py-4 whitespace-nowrap text-sm text-gray-300">
                    <span class="inline-flex px-2 py-1 rounded-full text-xs font-semibold bg-gray-700 text-gray-300">
                      {provider_name(donation.provider)}
                    </span>
                  </td>
                  <td :if={@show_goal} class="px-6 py-4 whitespace-nowrap text-sm text-gray-300">
                    <.link
                      :if={donation.goal}
                      navigate={"/admin/donations/goals/#{donation.goal.id}"}
                      class="text-blue-400 hover:text-blue-300"
                    >
                      {donation.goal.title}
                    </.link>
                    <span :if={is_nil(donation.goal)}>—</span>
                  </td>
                  <td class="px-6 py-4 whitespace-nowrap">
                    <span class={[
                      "inline-flex px-2 py-1 text-xs font-semibold rounded-full",
                      case donation.status do
                        :created -> "bg-blue-100 text-blue-800"
                        :refunded -> "bg-red-100 text-red-800"
                      end
                    ]}>
                      {String.capitalize(to_string(donation.status))}
                    </span>
                  </td>
                  <td class="px-6 py-4 whitespace-nowrap text-sm text-gray-300">
                    {Calendar.strftime(donation.created_at, "%b %d, %Y")}
                  </td>
                  <td class="px-6 py-4 whitespace-nowrap text-sm font-medium">
                    <button
                      phx-click="delete_donation"
                      phx-value-donation_id={donation.id}
                      data-confirm={gettext("Are you sure you want to revoke this donation?")}
                      class="inline-flex items-center px-3 py-1 rounded-md text-sm font-medium bg-red-600 hover:bg-red-700 text-white transition-colors"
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
                    </button>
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
end
