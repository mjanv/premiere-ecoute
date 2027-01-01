defmodule PremiereEcouteWeb.Api.Backlog.ItemControllerTest do
  use PremiereEcouteWeb.ApiCase, async: false

  import Hammox

  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Sessions

  @id "7aJuG4TFXa2hmE4z1yxc3n"
  @controller Backlog.ItemController

  setup :verify_on_exit!

  setup %{conn: conn} do
    user = user_fixture(%{role: :streamer})
    PremiereEcouteCore.FeatureFlag.enable(:backlog, for_actor: user)
    {:ok, conn: conn |> auth(user) |> put_req_header("content-type", "application/json"), user: user}
  end

  defp add(user, attrs \\ %{artist: "Rosalía", name: "Lux"}) do
    {:ok, pick} = Sessions.Backlog.add_entry(user.id, attrs)
    pick
  end

  defp album,
    do: album_fixture(%{provider_ids: %{spotify: @id}, name: "LUX", artists: [%Artist{name: "ROSALÍA"}]}) |> Album.put_artist()

  test "needs a token, of a streamer", %{conn: conn} do
    assert build_conn() |> get("/api/backlog") |> json_response(401)

    viewer = build_conn() |> auth(user_fixture(%{role: :viewer})) |> put_req_header("content-type", "application/json")
    assert viewer |> get("/api/backlog") |> response(403, op(@controller, :index))
    assert viewer |> post("/api/backlog", "{}") |> json_response(403)
    assert viewer |> patch("/api/backlog/1", "{}") |> json_response(403)
    assert viewer |> delete("/api/backlog/1") |> json_response(403)

    assert conn |> get("/api/backlog") |> json_response(200)
  end

  test "lists the items", %{conn: conn, user: user} do
    add(user)
    add(user_fixture())

    assert %{"total" => 1, "items" => [%{"title" => "Lux"}]} =
             conn |> get("/api/backlog?state=coming") |> response(200, op(@controller, :index))

    assert %{"error" => _} = conn |> get("/api/backlog?planned_from=friday") |> response(422, op(@controller, :index))
  end

  test "adds an item", %{conn: conn, user: user} do
    body = Jason.encode!(%{artist: "Rosalía", title: "Lux", release: "2027-05", planned_on: "2027-05-14"})

    assert %{"item" => %{"id" => id, "release" => "2027-05", "planned_on" => "2027-05-14", "warnings" => ["unconfirmed_release"]}} =
             conn |> post("/api/backlog", body) |> response(201, op(@controller, :create))

    assert [%{id: ^id}] = Sessions.Backlog.list_for_user(user.id)
  end

  test "adds an album of Spotify", %{conn: conn} do
    expect(SpotifyApi.Mock, :get_album, fn @id -> {:ok, album()} end)
    body = Jason.encode!(%{spotify_album: "spotify:album:#{@id}"})

    assert %{"item" => %{"title" => "LUX", "state" => "ready"}} =
             conn |> post("/api/backlog", body) |> response(201, op(@controller, :create))
  end

  test "changes what is given, null clears", %{conn: conn, user: user} do
    pick = add(user, %{artist: "Rosalía", name: "Lux", release: "2027-05-14"})
    {:ok, _} = Sessions.Backlog.plan_entry(user.id, pick.id, ~D[2099-05-14])

    assert %{"item" => %{"title" => "Lux", "release" => "2027-05-14", "planned_on" => nil}} =
             conn |> patch("/api/backlog/#{pick.id}", ~s({"planned_on": null})) |> response(200, op(@controller, :update))

    assert %{"error" => error} =
             conn |> patch("/api/backlog/#{pick.id}", ~s({"release": "spring"})) |> response(422, op(@controller, :update))

    assert error =~ "2027-Q2"
    assert conn |> patch("/api/backlog/#{pick.id}", ~s({"artist": 12})) |> response(422, op(@controller, :update))
  end

  test "removes an item", %{conn: conn, user: user} do
    pick = add(user)
    assert %{"ok" => true} = conn |> delete("/api/backlog/#{pick.id}") |> response(200, op(@controller, :delete))
    assert Sessions.Backlog.list_for_user(user.id) == []
  end

  test "the items of someone else are not found", %{conn: conn} do
    pick = add(user_fixture())

    for id <- [pick.id, "nope"] do
      assert conn |> patch("/api/backlog/#{id}", ~s({"title": "x"})) |> json_response(404)
      assert conn |> delete("/api/backlog/#{id}") |> response(404, op(@controller, :delete))
    end
  end

  test "is in the specification of a streamer only", %{conn: conn} do
    assert %{"paths" => %{"/api/backlog" => _}} = conn |> get("/api/openapi") |> json_response(200)

    viewer = build_conn() |> auth(user_fixture(%{role: :viewer})) |> get("/api/openapi") |> json_response(200)
    refute Map.has_key?(viewer["paths"], "/api/backlog")
  end
end
