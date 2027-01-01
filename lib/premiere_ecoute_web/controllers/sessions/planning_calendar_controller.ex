defmodule PremiereEcouteWeb.Sessions.PlanningCalendarController do
  @moduledoc """
  Serves the public planning of a streamer to the calendar apps.

  Unauthenticated and without content negotiation, as these apps send arbitrary Accept headers.
  """

  use PremiereEcouteWeb, :controller

  alias PremiereEcoute.Sessions.Backlog

  @doc "Serves the calendar of a streamer, not found as long as their planning is private."
  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, %{"username" => username}) do
    case Backlog.get_public_planner(username) do
      nil ->
        send_resp(conn, 404, "Calendar not found")

      user ->
        conn
        |> put_resp_content_type("text/calendar")
        |> send_resp(200, Backlog.render_calendar(user, url(~p"/sessions/#{user.username}/planning")))
    end
  end
end
