defmodule PremiereEcouteWeb.Twitch.HistoryLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Twitch.History

  defp zip_binary(request_id) do
    metadata =
      Jason.encode!(%{
        "Username" => "someone",
        "UserID" => "1",
        "RequestID" => request_id,
        "StartTime" => "2019-06-14T22:01:14.843812Z",
        "EndTime" => "2024-01-06T23:00:00Z"
      })

    {:ok, {_name, binary}} = :zip.create(~c"export.zip", [{~c"request/metadata.json", metadata}], [:memory])
    binary
  end

  defp stored_file(user) do
    source = Path.join(System.tmp_dir!(), "history-#{System.unique_integer([:positive])}.zip")
    File.write!(source, zip_binary("abc"))
    {:ok, id} = History.store(user.id, source)
    File.rm(source)
    on_exit(fn -> File.rm(History.file_path(user.id, id)) end)
    id
  end

  describe "authentication" do
    test "redirects anonymous visitors from upload and view pages", %{conn: conn} do
      assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(conn, ~p"/twitch/history")

      assert {:error, {:redirect, %{to: "/users/log-in"}}} =
               live(conn, ~p"/twitch/history/#{Ecto.UUID.generate()}")
    end
  end

  describe "upload" do
    setup :register_and_log_in_user

    test "stores the zip under a server-generated UUID, ignoring the RequestID", %{conn: conn, user: user} do
      {:ok, lv, _html} = live(conn, ~p"/twitch/history")

      upload =
        file_input(lv, "form", :request, [
          %{name: "export.zip", content: zip_binary("../../../../tmp/pwned"), type: "application/zip"}
        ])

      render_upload(upload, "export.zip")

      {:error, {:live_redirect, %{to: "/twitch/history/" <> id}}} = lv |> form("form") |> render_submit()

      on_exit(fn -> File.rm(History.file_path(user.id, id)) end)

      assert History.valid_id?(id)
      assert File.exists?(History.file_path(user.id, id))
      refute File.exists?("/tmp/pwned.zip")
    end
  end

  describe "view" do
    setup :register_and_log_in_user

    test "mounts for the owner", %{conn: conn, user: user} do
      id = stored_file(user)
      assert {:ok, _lv, _html} = live(conn, ~p"/twitch/history/#{id}")
    end

    test "rejects a traversal attempt in the id", %{conn: conn} do
      assert {:error, {:redirect, %{to: "/twitch/history"}}} = live(conn, "/twitch/history/..%2F..%2F..%2Fetc%2Fpasswd")
    end

    test "rejects another user's history", %{conn: conn} do
      other = user_fixture()
      id = stored_file(other)

      assert {:error, {:redirect, %{to: "/twitch/history"}}} = live(conn, ~p"/twitch/history/#{id}")
    end
  end

  describe "History.file_path/2" do
    test "raises on ids that are not UUIDs" do
      assert_raise ArgumentError, fn -> History.file_path(1, "../../tmp/x") end
      assert_raise ArgumentError, fn -> History.file_path(1, "ABCDEF") end
    end
  end
end
