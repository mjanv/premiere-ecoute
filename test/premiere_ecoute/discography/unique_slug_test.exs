defmodule PremiereEcoute.Discography.UniqueSlugTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Discography.Single

  defp album(id, artist) do
    Album.create(album_fixture(%{name: "Désobéissance", provider_ids: %{spotify: id}, artists: [%Artist{name: artist}]}))
  end

  defp single(id, artist) do
    Single.create(%Single{name: "Désobéissance", provider_ids: %{spotify: id}, artists: [%Artist{name: artist}]})
  end

  for kind <- [:album, :single] do
    test "a #{kind} whose name is taken gets its artist, then a number" do
      slugs =
        for {id, artist} <- [{"slug_1", "Mylène Farmer"}, {"slug_2", "Daft Punk"}, {"slug_3", "Daft Punk"}] do
          {:ok, record} = unquote(kind)(id, artist)
          record.slug
        end

      assert slugs == ["desobeissance", "desobeissance-daft-punk", "desobeissance-daft-punk-2"]
    end
  end

  test "an artist whose slug is taken gets a number" do
    {:ok, _} = Artist.create(%{name: "Beyoncé"})
    {:ok, artist} = Artist.create(%{name: "Beyonce"})

    assert artist.slug == "beyonce-2"
    assert Artist.get_by_slug("beyonce").name == "Beyoncé"
  end

  test "an update keeps the slug" do
    {:ok, _} = album("slug_1", "Mylène Farmer")
    {:ok, album} = album("slug_2", "Daft Punk")
    {:ok, updated} = Album.update(album, %{name: "Discovery"})

    assert updated.slug == "desobeissance-daft-punk"
  end

  test "a long name leaves room for the number" do
    name = String.duplicate("a", 250)

    for id <- ["slug_1", "slug_2", "slug_3"] do
      assert {:ok, _} = Album.create(album_fixture(%{name: name, provider_ids: %{spotify: id}}))
    end
  end
end
