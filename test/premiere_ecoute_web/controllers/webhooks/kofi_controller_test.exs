defmodule PremiereEcouteWeb.Webhooks.KofiControllerTest do
  use PremiereEcouteWeb.ConnCase, async: false

  import ExUnit.CaptureLog

  alias PremiereEcoute.Donations

  setup do
    previous = Application.get_env(:premiere_ecoute, :kofi_webhook_token)
    Application.put_env(:premiere_ecoute, :kofi_webhook_token, "tok")
    on_exit(fn -> Application.put_env(:premiere_ecoute, :kofi_webhook_token, previous) end)
  end

  defp payload(attrs \\ %{}) do
    Map.merge(
      %{
        "verification_token" => "tok",
        "message_id" => "m1",
        "timestamp" => "2026-12-31T10:00:00Z",
        "type" => "Donation",
        "is_public" => true,
        "from_name" => "Jo",
        "message" => "Hi",
        "amount" => "3.00",
        "url" => "https://ko-fi.com/x",
        "email" => "jo@example.com",
        "currency" => "EUR",
        "is_subscription_payment" => false,
        "is_first_subscription_payment" => false,
        "kofi_transaction_id" => "tx-1",
        "shop_items" => nil,
        "tier_name" => nil,
        "shipping" => nil
      },
      attrs
    )
  end

  defp notify(conn, payload) do
    body = URI.encode_query(%{"data" => Jason.encode!(payload)})

    {resp, _log} =
      with_log(fn ->
        conn |> put_req_header("content-type", "application/x-www-form-urlencoded") |> post("/webhooks/kofi", body)
      end)

    resp
  end

  defp goal do
    {:ok, goal} =
      Donations.create_goal(%{
        title: "Servers",
        target_amount: 100,
        currency: "EUR",
        start_date: Date.add(Date.utc_today(), -1),
        end_date: Date.add(Date.utc_today(), 30)
      })

    {:ok, goal} = Donations.enable_goal(goal)
    goal
  end

  test "records a tip on the active goal, without the token", %{conn: conn} do
    goal = goal()
    assert notify(conn, payload()).status == 200
    assert [d] = Donations.all_donations()
    assert {d.provider, d.external_id, d.donor_name, d.goal_id, d.currency} == {:kofi, "tx-1", "Jo", goal.id, "EUR"}
    assert Decimal.equal?(d.amount, "3.00")
    assert d.created_at == ~U[2026-12-31 10:00:00Z]
    refute Map.has_key?(d.payload, "verification_token")
  end

  test "acknowledges a payment sent again without recording it twice", %{conn: conn} do
    for _ <- 1..2, do: assert(notify(conn, payload()).status == 200)
    goal()
    assert notify(conn, payload()).status == 200
    assert length(Donations.all_donations()) == 1
  end

  test "records a private membership without its name, and ignores sales", %{conn: conn} do
    assert notify(conn, payload(%{"type" => "Subscription", "is_public" => false})).status == 200

    for t <- ["Shop Order", "Commission"],
        do: assert(notify(conn, payload(%{"type" => t, "kofi_transaction_id" => t})).status == 200)

    assert [%{donor_name: nil}] = Donations.all_donations()
  end

  test "rejects a wrong or missing token, and unreadable payloads", %{conn: conn} do
    assert notify(conn, payload(%{"verification_token" => "no"})).status == 401
    assert notify(conn, Map.delete(payload(), "verification_token")).status == 401
    assert notify(conn, payload(%{"amount" => "abc"})).status == 400
    assert notify(conn, payload(%{"amount" => "0.00"})).status == 500
    assert with_log(fn -> post(conn, "/webhooks/kofi", %{"data" => "{"}) end) |> elem(0) |> Map.get(:status) == 400

    for v <- [nil, ""] do
      Application.put_env(:premiere_ecoute, :kofi_webhook_token, v)
      assert notify(conn, payload(%{"verification_token" => v})).status == 401
    end

    assert Donations.all_donations() == []
  end
end
