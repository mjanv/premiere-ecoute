defmodule PremiereEcouteWeb.Wrapped.SongController do
  @moduledoc """
  Streams the song of the last card of the streamer retrospective to logged-in users.

  The file is neither in the repository nor in the release: it is put once in the object store (see `docs/guides/deployment.md`), which deployments do not touch.
  """

  use PremiereEcouteWeb, :controller

  alias PremiereEcoute.Podcasts.Storage

  @key "wrapped/end_song.mp3"

  @doc "Streams the song, kept by the browser for a week: the page loads it ahead, then plays it."
  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, _params) do
    conn
    |> register_before_send(fn
      %{status: status} = conn when status in [200, 206] -> put_resp_header(conn, "cache-control", "private, max-age=604800")
      conn -> conn
    end)
    |> Storage.send_object(@key, "audio/mpeg")
  end
end
