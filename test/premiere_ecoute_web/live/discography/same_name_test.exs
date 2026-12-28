defmodule PremiereEcouteWeb.Discography.SameNameTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Artist

  test "two albums with the same name each have their page", %{conn: conn} do
    for {id, artist} <- [{"same_1", "Mylène Farmer"}, {"same_2", "Daft Punk"}] do
      {:ok, album} =
        Album.create(album_fixture(%{name: "Désobéissance", provider_ids: %{spotify: id}, artists: [%Artist{name: artist}]}))

      {:ok, _view, html} = live(conn, ~p"/discography/albums/#{album.slug}")
      assert html =~ artist
    end
  end
end
