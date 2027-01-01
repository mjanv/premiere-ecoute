defmodule PremiereEcoute.Repo.Migrations.FillReleaseDateOfAlbumPicks do
  use Ecto.Migration

  # The entries added before they kept the release date of their album, when it is known here
  def up do
    execute("""
    UPDATE album_picks p SET release_date = a.release_date, release_precision = 'day', release_estimated = false
    FROM albums a
    WHERE a.provider_ids->>'spotify' = p.album_id AND a.release_date IS NOT NULL AND p.release_date IS NULL
    """)
  end

  def down, do: :ok
end
