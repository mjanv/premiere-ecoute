defmodule PremiereEcouteWeb.Sessions.FeedController do
  @moduledoc """
  Serves the RSS feeds of public and protected listening sessions: those of every streamer, or of a single one.

  Unauthenticated and without content negotiation, as feed readers send arbitrary Accept headers.
  Sent as `application/xml`: browsers display it, while they download `application/rss+xml`.
  """

  use PremiereEcouteWeb, :controller

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Sessions

  @doc """
  Serves the RSS feed of the latest non-private sessions of the platform.
  """
  @spec index(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index(conn, _params) do
    send_feed(conn, Sessions.render_feed(urls(url(~p"/sessions/feed.xml"), & &1.user.username)))
  end

  @doc """
  Serves the RSS feed of a user, empty when all their sessions are private.
  """
  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, %{"username" => username}) do
    case Accounts.get_user_by_username(username) do
      nil ->
        send_resp(conn, 404, "Feed not found")

      user ->
        send_feed(conn, Sessions.render_feed(user, urls(url(~p"/sessions/#{username}/feed.xml"), fn _session -> username end)))
    end
  end

  defp urls(self, username) do
    %{
      self: self,
      link: url(~p"/"),
      session: fn session -> url(~p"/sessions/#{username.(session)}/#{session}/retrospective") end
    }
  end

  defp send_feed(conn, xml) do
    conn
    |> put_resp_content_type("application/xml")
    |> send_resp(200, xml)
  end
end
