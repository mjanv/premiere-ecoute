defmodule PremiereEcoute.Repo.Migrations.MakeDiscographySlugsUnique do
  use Ecto.Migration

  import Ecto.Query

  # Table => its join table with the artists, and the column that points back to it
  @tables [
    {"albums", {"album_artists", :album_id}},
    {"singles", {"single_artists", :single_id}},
    {"artists", nil}
  ]

  def up do
    for {table, join} <- @tables do
      drop_if_exists index(table, [:slug])
      flush()
      rename_duplicates(table, join)
      create unique_index(table, [:slug])
    end
  end

  def down do
    for {table, _join} <- @tables do
      drop index(table, [:slug])
      create index(table, [:slug])
    end
  end

  # The oldest row keeps its slug, so its links still work. The others get "<slug>-<artist>", or
  # "<slug>-<artist>-<id>" when that is taken too.
  defp rename_duplicates(table, join) do
    rows =
      repo().all(
        from(r in table, where: not is_nil(r.slug), order_by: r.id, select: {r.id, r.slug})
      )

    oldest = rows |> Enum.uniq_by(&elem(&1, 1)) |> MapSet.new()

    Enum.reduce(rows, MapSet.new(rows, &elem(&1, 1)), fn {id, slug} = row, taken ->
      if MapSet.member?(oldest, row) do
        taken
      else
        base =
          [slug, artist(join, id)]
          |> Enum.reject(&is_nil/1)
          |> Enum.join("-")
          |> String.slice(0, 200)

        new = if MapSet.member?(taken, base), do: "#{base}-#{id}", else: base
        repo().update_all(from(r in table, where: r.id == ^id), set: [slug: new])
        MapSet.put(taken, new)
      end
    end)
  end

  defp artist(nil, _id), do: nil

  defp artist({join_table, key}, id) do
    from(j in join_table,
      join: ar in "artists",
      on: ar.id == j.artist_id,
      where: field(j, ^key) == ^id,
      order_by: ar.id,
      limit: 1,
      select: ar.name
    )
    |> repo().one()
    |> then(&(&1 && Slug.slugify(&1)))
  end
end
