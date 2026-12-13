defmodule PremiereEcouteWeb.Changelog.ChangelogLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PremiereEcouteWeb.Static.Changelog

  defp items, do: Enum.flat_map(Changelog.all_entries(), & &1.items)

  describe "/changelog" do
    test "lists every month and its items", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/changelog")

      for entry <- Changelog.all_entries() do
        assert has_element?(lv, ".changelog-month-title a[href='/changelog/#{entry.id}']", entry.title)
      end

      for item <- items() do
        assert has_element?(lv, ".changelog-item[data-kind='#{item.kind}'] .changelog-item-title", item.title)
      end
    end

    test "opens details in a modal only for items that have some", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/changelog")

      {with_details, without_details} = Enum.split_with(items(), & &1.details)

      assert with_details != [], "the demo needs at least one item with details"

      for item <- with_details do
        assert has_element?(lv, "#change-#{item.id}")
        assert has_element?(lv, "#change-#{item.id}-open")
      end

      for item <- without_details do
        refute has_element?(lv, "#change-#{item.id}")
      end
    end
  end

  describe "/changelog/:id" do
    test "shows a single month", %{conn: conn} do
      [entry | _] = Changelog.all_entries()

      {:ok, lv, _html} = live(conn, ~p"/changelog/#{entry.id}")

      assert has_element?(lv, "h1", entry.title)
      assert has_element?(lv, "a[href='/changelog']")
    end

    test "redirects an unknown month to the changelog", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/changelog"}}} = live(conn, ~p"/changelog/1999-01")
    end
  end
end
