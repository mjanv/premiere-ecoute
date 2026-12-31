defmodule PremiereEcouteWeb.Admin.Donations.DonationsLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Donations

  defp tip(id, name) do
    Donations.create_donation(%{
      provider: :kofi,
      amount: Decimal.new("3.00"),
      currency: "EUR",
      external_id: id,
      donor_name: name,
      payload: %{}
    })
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

  test "lists, revokes and shows Ko-fi donations, with or without a goal", %{conn: conn} do
    {:ok, _} = tip("tx-1", "Jo")
    goal = goal()
    {:ok, _} = tip("tx-2", nil)
    conn = log_in_user(conn, user_fixture(%{role: :admin}))

    {:ok, view, html} = live(conn, ~p"/admin/donations")
    assert html =~ "Ko-fi"
    [private, public] = Donations.all_donations(order_by: [desc: :id])
    assert has_element?(view, "#donation-#{public.id}", "Jo")
    assert has_element?(view, "#donation-#{private.id}", "Servers")
    view |> element("#donation-#{public.id} button") |> render_click()
    assert has_element?(view, "#donation-#{public.id}", "Refunded")

    {:ok, view, _} = live(conn, "/admin/donations/goals/#{goal.id}")
    assert has_element?(view, "#donation-#{private.id}", "Ko-fi")
    {:ok, _, html} = live(conn, "/admin/donations/overlay")
    assert html =~ "Anonym"
  end
end
