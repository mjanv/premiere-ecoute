defmodule PremiereEcouteWeb.Webhooks.KofiController do
  @moduledoc """
  Ko-fi webhook handler controller.

  Ko-fi posts a form with a single `data` field, a JSON document which carries the verification token of the account. Tips and memberships are recorded as donations; shop orders and commissions are acknowledged and ignored. Ko-fi has no refund event: refunds are revoked by hand in the admin pages.

  `KOFI_WEBHOOK_TOKEN` is optional: while it isn't configured, every request is rejected.

  ## Resources

  - [Ko-fi webhooks](https://ko-fi.com/manage/webhooks)
  """

  use PremiereEcouteWeb, :controller

  require Logger

  alias PremiereEcoute.Donations
  alias PremiereEcoute.Events.Kofi.PaymentReceived
  alias PremiereEcoute.Telemetry.ApiMetrics

  @donation_types ["Donation", "Subscription"]

  @doc """
  Processes a Ko-fi webhook event.

  Answers 200 once the payment is recorded, already known or ignored, 401 for a wrong token, 400 for an unreadable payload, and 500 when the donation could not be recorded.
  """
  @spec handle(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def handle(conn, _params) do
    with {:ok, payload} <- decode(conn.body_params),
         :ok <- verify(payload),
         {:ok, payment} <- PaymentReceived.parse(payload) do
      ApiMetrics.webhook_event(:kofi, payment.type)
      send_resp(conn, record(payment, payload), "")
    else
      {:error, :unauthorized} ->
        Logger.warning("Rejected Ko-fi webhook: invalid token, or none configured")
        send_resp(conn, 401, "")

      {:error, :invalid_payload} ->
        Logger.warning("Invalid Ko-fi webhook payload")
        send_resp(conn, 400, "Invalid payload")
    end
  end

  defp decode(%{"data" => data}) when is_binary(data) do
    case Jason.decode(data) do
      {:ok, %{} = payload} -> {:ok, payload}
      _ -> {:error, :invalid_payload}
    end
  end

  defp decode(_), do: {:error, :invalid_payload}

  defp verify(payload) do
    token = Application.get_env(:premiere_ecoute, :kofi_webhook_token)
    received = payload["verification_token"]

    if is_binary(token) and token != "" and is_binary(received) and Plug.Crypto.secure_compare(token, received),
      do: :ok,
      else: {:error, :unauthorized}
  end

  defp record(%PaymentReceived{type: type} = payment, payload) when type in @donation_types do
    %{
      amount: payment.amount,
      currency: payment.currency,
      provider: :kofi,
      status: :created,
      external_id: payment.transaction_id,
      # The name is shown on the overlay: a private payment stays anonymous
      donor_name: if(payment.public?, do: payment.from_name),
      # The token is a secret, and the address of a buyer is of no use here
      payload: Map.drop(payload, ["verification_token", "shipping"]),
      created_at: payment.created_at
    }
    |> Donations.create_donation()
    |> case do
      {:ok, _donation} ->
        200

      {:error, reason} ->
        if duplicate?(reason) do
          Logger.info("Ko-fi payment already recorded: transaction_id=#{payment.transaction_id}")
          200
        else
          Logger.error(
            "Failed to record Ko-fi payment: transaction_id=#{payment.transaction_id} errors=#{inspect(errors(reason))}"
          )

          500
        end
    end
  end

  defp record(%PaymentReceived{} = payment, _payload) do
    Logger.info("Ko-fi payment ignored: type=#{inspect(payment.type)} transaction_id=#{payment.transaction_id}")
    200
  end

  defp duplicate?(%Ecto.Changeset{errors: errors}) do
    match?({_, [constraint: :unique, constraint_name: _]}, errors[:external_id])
  end

  defp duplicate?(_), do: false

  defp errors(%Ecto.Changeset{errors: errors}), do: errors
  defp errors(reason), do: reason
end
