defmodule PremiereEcouteWeb.Mcp.Components.BacklogTest do
  # Calls the tools through the server, as clients do: what it drops or casts is part of the result
  use PremiereEcoute.DataCase, async: false

  import Hammox

  alias Hermes.Server.Frame
  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcouteWeb.Mcp.Server

  @id "7aJuG4TFXa2hmE4z1yxc3n"
  @tools ~w(list_backlog add_backlog_item update_backlog_item remove_backlog_item)

  setup :verify_on_exit!

  setup do
    user = user_fixture(%{role: :streamer})
    PremiereEcouteCore.FeatureFlag.enable(:backlog, for_actor: user)
    {:ok, user: user}
  end

  defp call(user, tool, arguments \\ %{}) do
    frame = Frame.assign(Frame.new(), :current_user, user)
    request = %{"method" => "tools/call", "params" => %{"name" => tool, "arguments" => arguments}}

    case Server.handle_request(request, frame) do
      {:reply, %{"isError" => true, "content" => [%{"text" => text}]}, _frame} -> {:error, text}
      {:reply, %{"content" => [%{"text" => text}]}, _frame} -> {:ok, Jason.decode!(text)}
      {:error, error, _frame} -> {:error, error}
    end
  end

  defp album,
    do: album_fixture(%{provider_ids: %{spotify: @id}, name: "LUX", artists: [%Artist{name: "ROSALÍA"}]}) |> Album.put_artist()

  defp add(user, attrs) do
    {:ok, pick} = Backlog.add_entry(user.id, attrs)
    pick
  end

  test "are for streamers and admins" do
    viewer = user_fixture(%{role: :viewer})

    for tool <- @tools do
      arguments = if tool in ~w(list_backlog add_backlog_item), do: %{}, else: %{"item_id" => 1}
      assert {:error, "Forbidden" <> _} = call(viewer, tool, arguments)
    end

    admin = user_fixture(%{role: :admin})
    PremiereEcouteCore.FeatureFlag.enable(:backlog, for_actor: admin)
    assert {:ok, _} = call(admin, "list_backlog")
  end

  describe "add_backlog_item" do
    test "adds an album that is not out, on a day", %{user: user} do
      assert {:ok, %{"item" => item}} =
               call(user, "add_backlog_item", %{
                 "artist" => "Rosalía",
                 "title" => "Lux",
                 "release" => "2027-Q2",
                 "planned_on" => "2027-05-14"
               })

      assert %{
               "artist" => "Rosalía",
               "title" => "Lux",
               "state" => "coming",
               "release" => "2027-Q2",
               "release_estimated" => false,
               "planned_on" => "2027-05-14",
               "warnings" => ["unconfirmed_release"]
             } = item
    end

    test "adds an artist whose next album is expected", %{user: user} do
      assert {:ok, %{"item" => %{"title" => nil, "release" => nil}}} = call(user, "add_backlog_item", %{"artist" => "Rihanna"})
    end

    test "says when the release is missing, until it is given", %{user: user} do
      assert {:ok, %{"item" => %{"id" => id, "warnings" => ["no_release"]}}} =
               call(user, "add_backlog_item", %{"artist" => "Blondie", "title" => "High Noon"})

      assert {:ok, %{"items" => [%{"warnings" => ["no_release"]}]}} = call(user, "list_backlog")

      assert {:ok, %{"item" => %{"release" => "2027-02-26", "warnings" => []}}} =
               call(user, "update_backlog_item", %{"item_id" => id, "release" => "2027-02-26"})
    end

    test "adds an album from its link", %{user: user} do
      expect(SpotifyApi.Mock, :get_album, fn @id -> {:ok, album()} end)

      assert {:ok, %{"item" => %{"title" => "LUX", "state" => "ready", "spotify_album_id" => @id, "warnings" => []}}} =
               call(user, "add_backlog_item", %{"spotify_album" => "https://open.spotify.com/album/#{@id}?si=1"})
    end

    test "refuses what it cannot read, and adds nothing", %{user: user} do
      for {arguments, message} <- [
            {%{"artist" => "X", "release" => "spring"}, "release"},
            {%{"artist" => "X", "planned_on" => "friday"}, "planned_on"},
            {%{"spotify_album" => "42"}, "spotify_album"},
            {%{}, "artist"}
          ] do
        assert {:error, text} = call(user, "add_backlog_item", arguments)
        assert text =~ message
      end

      assert Backlog.list_for_user(user.id) == []
    end

    test "says when Spotify does not have the album", %{user: user} do
      expect(SpotifyApi.Mock, :get_album, fn _ -> {:error, "Spotify API error: 404"} end)
      assert {:error, text} = call(user, "add_backlog_item", %{"spotify_album" => @id})
      assert text =~ "Spotify"
    end
  end

  describe "update_backlog_item" do
    test "plans, moves, then takes off the planning", %{user: user} do
      pick = add(user, %{album_id: "a", name: "Discovery", artist: "Daft Punk"})

      for {text, expected} <- [{"2027-05-14", "2027-05-14"}, {"2027-05-15", "2027-05-15"}, {"", nil}] do
        assert {:ok, %{"item" => %{"planned_on" => ^expected}}} =
                 call(user, "update_backlog_item", %{"item_id" => pick.id, "planned_on" => text})
      end
    end

    test "changes only what it is given, and clears what is empty", %{user: user} do
      pick = add(user, %{artist: "Rosalía", name: "Lux", release: "2027-05-14"})

      assert {:ok, %{"item" => %{"title" => "Lux", "release" => "2027-05-14", "release_estimated" => true}}} =
               call(user, "update_backlog_item", %{"item_id" => pick.id, "release_estimated" => true})

      assert {:ok, %{"item" => %{"title" => nil, "release" => nil, "artist" => "Rosalía"}}} =
               call(user, "update_backlog_item", %{"item_id" => pick.id, "title" => "", "release" => ""})
    end

    test "gives its album to an entry", %{user: user} do
      pick = add(user, %{artist: "Rosalía", release: "2027"})
      expect(SpotifyApi.Mock, :get_album, fn @id -> {:ok, album()} end)

      assert {:ok, %{"item" => %{"title" => "LUX", "state" => "ready"}}} =
               call(user, "update_backlog_item", %{"item_id" => pick.id, "spotify_album" => @id})
    end

    test "changes nothing when one of the values is wrong", %{user: user} do
      pick = add(user, %{artist: "Rosalía", name: "Lux"})

      assert {:error, _} = call(user, "update_backlog_item", %{"item_id" => pick.id, "title" => "Luz", "planned_on" => "friday"})
      assert {:ok, %{name: "Lux"}} = Backlog.get_entry(user.id, pick.id)
    end
  end

  describe "list_backlog" do
    test "filters by state and by planned day", %{user: user} do
      add(user, %{artist: "Adele", name: "35", release: "2027-Q2"})
      add(user, %{artist: "Frank Ocean"})
      pick = add(user, %{album_id: "a", name: "Discovery", artist: "Daft Punk"})
      {:ok, _} = Backlog.plan_entry(user.id, pick.id, ~D[2099-05-14])

      assert {:ok, %{"total" => 3, "items" => [%{"title" => "Discovery"} | _]}} = call(user, "list_backlog")
      assert {:ok, %{"total" => 2}} = call(user, "list_backlog", %{"state" => "coming"})
      assert {:ok, %{"items" => [%{"title" => "Discovery"}]}} = call(user, "list_backlog", %{"state" => "ready"})

      assert {:ok, %{"items" => [%{"title" => "Discovery"}]}} =
               call(user, "list_backlog", %{"planned_from" => "2099-05-14", "planned_to" => "2099-05-14"})

      assert {:ok, %{"items" => []}} = call(user, "list_backlog", %{"planned_from" => "2099-05-15"})
      assert {:error, _} = call(user, "list_backlog", %{"state" => "nope"})
    end

    test "says an album was not streamed", %{user: user} do
      pick = add(user, %{album_id: "a", name: "Discovery", artist: "Daft Punk"})
      {:ok, _} = Backlog.plan_entry(user.id, pick.id, ~D[2020-01-01])

      assert {:ok, %{"items" => [%{"warnings" => ["not_streamed"]}]}} = call(user, "list_backlog")
    end

    test "gives 50 items at most", %{user: user} do
      for n <- 1..52, do: add(user, %{artist: "Artist", name: "Album #{n}"})
      assert {:ok, %{"total" => 52, "items" => items}} = call(user, "list_backlog")
      assert length(items) == 50
    end
  end

  test "remove_backlog_item", %{user: user} do
    pick = add(user, %{artist: "Rosalía"})
    assert {:ok, %{"removed" => true}} = call(user, "remove_backlog_item", %{"item_id" => pick.id})
    assert Backlog.list_for_user(user.id) == []
  end

  test "the items of someone else are not found", %{user: user} do
    pick = add(user_fixture(), %{artist: "Rosalía"})

    for tool <- ~w(update_backlog_item remove_backlog_item) do
      assert {:error, "Item not found" <> _} = call(user, tool, %{"item_id" => pick.id})
    end
  end
end
