defmodule PremiereEcouteWeb.Api.Collection.CollectionNameApiTest do
  use PremiereEcouteWeb.ApiCase, async: true

  import PremiereEcoute.Collections.CollectionSessionFixtures

  alias PremiereEcouteWeb.Api.Collection.DashboardController

  defp get_collection(conn, attrs) do
    user = user_fixture(%{role: :streamer})
    collection_session_fixture(user, Map.put(attrs, :status, :active))

    conn
    |> auth(user)
    |> get(~p"/api/collection")
    |> response(200, op(DashboardController, :show))
  end

  describe "GET /api/collection" do
    test "returns the name of the collection", %{conn: conn} do
      assert %{"name" => "Summer cleanup"} = get_collection(conn, %{name: "Summer cleanup"})
    end

    test "returns a null name for a collection without one", %{conn: conn} do
      assert %{"name" => nil} = get_collection(conn, %{})
    end
  end
end
