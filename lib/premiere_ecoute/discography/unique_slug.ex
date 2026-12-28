defmodule PremiereEcoute.Discography.UniqueSlug do
  @moduledoc """
  Keeps the slugs of albums, singles and artists unique, since their pages are found by slug.
  """

  import Ecto.Changeset
  import Ecto.Query

  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Repo

  @doc """
  Changes the slug of a new record when another one has it.

  Works of different artists can share a name: "hello", then "hello-adele", "hello-adele-2"... Without artists,
  only the number is added: "beyonce", then "beyonce-2".
  """
  @spec put(Ecto.Changeset.t(), [Artist.t()]) :: Ecto.Changeset.t()
  def put(changeset, artists \\ [])

  def put(%Ecto.Changeset{valid?: true, changes: %{slug: slug}, data: %schema{}} = changeset, artists) when is_binary(slug) do
    names = artists |> Enum.take(1) |> Enum.map(& &1.name)
    base = [slug | names] |> Enum.join("-") |> Slug.slugify() |> String.slice(0, 200)

    [slug, base]
    |> Stream.concat(Stream.map(Stream.iterate(2, &(&1 + 1)), &"#{base}-#{&1}"))
    |> Enum.find(&(not Repo.exists?(from(s in schema, where: s.slug == ^&1))))
    |> then(&put_change(changeset, :slug, &1))
  end

  def put(changeset, _artists), do: changeset
end
