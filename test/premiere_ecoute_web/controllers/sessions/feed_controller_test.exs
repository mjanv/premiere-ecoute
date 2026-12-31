defmodule PremiereEcouteWeb.Sessions.FeedControllerTest do
  use PremiereEcouteWeb.ConnCase, async: true

  alias PremiereEcoute.Discography.Album

  setup do
    %{user: user_fixture(%{username: "rss_streamer", role: :streamer})}
  end

  defp ended(user, attrs) do
    session_fixture(
      Map.merge(%{user_id: user.id, status: :stopped, visibility: :public, ended_at: ~U[2026-12-01 20:00:00Z]}, attrs)
    )
  end

  test "lists ended sessions, most recent first, with a link that opens anonymously", %{conn: conn, user: user} do
    old = ended(user, %{source: :free, name: "Rock & <Roll>", album_id: nil})
    {:ok, album} = Album.create(album_fixture())
    new = ended(user, %{album_id: album.id, ended_at: ~U[2026-12-02 20:00:00Z]})

    resp = conn |> put_req_header("accept", "application/rss+xml") |> get(~p"/sessions/rss_streamer/feed.xml")
    assert resp |> get_resp_header("content-type") |> hd() =~ "application/xml"
    body = response(resp, 200)
    {_, _} = body |> String.to_charlist() |> :xmerl_scan.string(quiet: true)
    assert body =~ "Rock &amp; &lt;Roll&gt;"
    assert body =~ "Wed, 02 Dec 2026 20:00:00 GMT"
    assert body =~ "/sessions/rss_streamer/#{new.share_token}/retrospective"
    assert :binary.match(body, new.share_token) < :binary.match(body, old.share_token)
    assert body =~ "<title>Sample Artist - Sample Album</title>"
    html = conn |> get(~p"/sessions/rss_streamer/#{new.share_token}/retrospective") |> html_response(200)
    assert html =~ ~s(rel="alternate")
  end

  test "leaves out private, unfinished and other users' sessions", %{conn: conn, user: user} do
    ended(user, %{visibility: :private})
    ended(user, %{status: :active, ended_at: nil})
    ended(user_fixture(), %{})

    refute conn |> get(~p"/sessions/rss_streamer/feed.xml") |> response(200) =~ "<item>"
  end

  test "returns 404 for an unknown user", %{conn: conn} do
    assert conn |> get(~p"/sessions/nobody/feed.xml") |> response(404)
  end

  test "the profile of a streamer advertises the feed, not the one of a viewer", %{conn: conn, user: user} do
    viewer = user_fixture(%{role: :viewer})
    conn = log_in_user(conn, viewer)
    html = conn |> get(~p"/users/#{user.username}") |> html_response(200)
    assert html =~ ~s(rel="alternate")
    assert html =~ "hero-rss"
    refute conn |> get(~p"/users/#{viewer.username}") |> html_response(200) =~ "/sessions/#{viewer.username}/feed.xml"
  end

  test "the platform feed lists the non-private sessions of every streamer and is linked in the footer", %{conn: conn, user: user} do
    other = user_fixture(%{username: "other_streamer", role: :streamer})
    free = %{source: :free, album_id: nil}
    old = ended(user, Map.merge(free, %{name: "First"}))
    new = ended(other, Map.merge(free, %{name: "Second", ended_at: ~U[2026-12-02 20:00:00Z]}))
    ended(user, Map.merge(free, %{name: "Members", visibility: :protected}))
    ended(other, Map.merge(free, %{name: "Hidden", visibility: :private}))

    body = conn |> get(~p"/sessions/feed.xml") |> response(200)
    assert body =~ "<title>rss_streamer: First</title>"
    assert body =~ "<title>other_streamer: Second</title>"
    assert body =~ "<title>rss_streamer: Members</title>"
    assert body =~ "/sessions/rss_streamer/#{old.share_token}/retrospective"
    assert body =~ "/sessions/other_streamer/#{new.share_token}/retrospective"
    assert :binary.match(body, "Second") < :binary.match(body, "First")
    refute body =~ "Hidden"

    assert conn |> get(~p"/legal/contact") |> html_response(200) =~ ~s(href="/sessions/feed.xml")
  end
end
