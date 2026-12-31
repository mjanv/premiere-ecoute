defmodule PremiereEcoute.Events.Kofi.PaymentReceived do
  @moduledoc """
  Represents a payment notified by a Ko-fi webhook.

  Ko-fi sends the same payload for its four types of payment: "Donation", "Subscription", "Shop Order" and "Commission".
  """

  @type t :: %__MODULE__{
          type: String.t(),
          transaction_id: String.t(),
          amount: Decimal.t(),
          currency: String.t(),
          from_name: String.t() | nil,
          public?: boolean(),
          created_at: DateTime.t()
        }

  defstruct [:type, :transaction_id, :amount, :currency, :from_name, :public?, :created_at]

  @doc """
  Parses a webhook payload into a PaymentReceived struct.
  """
  @spec parse(map()) :: {:ok, t()} | {:error, :invalid_payload}
  def parse(
        %{"type" => type, "kofi_transaction_id" => id, "amount" => amount, "currency" => currency, "timestamp" => timestamp} =
          payload
      )
      when is_binary(type) and is_binary(id) and is_binary(amount) and is_binary(currency) and is_binary(timestamp) do
    with {amount, ""} <- Decimal.parse(amount),
         {:ok, created_at, _offset} <- DateTime.from_iso8601(timestamp) do
      {:ok,
       %__MODULE__{
         type: type,
         transaction_id: id,
         amount: amount,
         currency: currency,
         from_name: payload["from_name"],
         public?: payload["is_public"] == true,
         created_at: created_at
       }}
    else
      _ -> {:error, :invalid_payload}
    end
  end

  def parse(_), do: {:error, :invalid_payload}
end
