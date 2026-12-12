defmodule PremiereEcoute.Repo.Migrations.ScopeAlbumTracksProviderIdsToAlbum do
  use Ecto.Migration

  # A provider track ID is the same on a single and on the album that later includes it,
  # so uniqueness only holds within one album. IF NOT EXISTS: databases that ran this migration
  # under its first timestamp (20261016120000) already have the indexes.

  def up do
    execute("DROP INDEX IF EXISTS album_tracks_spotify_id_unique")
    execute("DROP INDEX IF EXISTS album_tracks_deezer_id_unique")

    execute(
      "CREATE UNIQUE INDEX IF NOT EXISTS album_tracks_album_spotify_id_unique ON album_tracks (album_id, (provider_ids->>'spotify')) WHERE provider_ids ? 'spotify'"
    )

    execute(
      "CREATE UNIQUE INDEX IF NOT EXISTS album_tracks_album_deezer_id_unique ON album_tracks (album_id, (provider_ids->>'deezer')) WHERE provider_ids ? 'deezer'"
    )
  end

  def down do
    execute("DROP INDEX IF EXISTS album_tracks_album_spotify_id_unique")
    execute("DROP INDEX IF EXISTS album_tracks_album_deezer_id_unique")

    execute(
      "CREATE UNIQUE INDEX IF NOT EXISTS album_tracks_spotify_id_unique ON album_tracks ((provider_ids->>'spotify')) WHERE provider_ids ? 'spotify'"
    )

    execute(
      "CREATE UNIQUE INDEX IF NOT EXISTS album_tracks_deezer_id_unique ON album_tracks ((provider_ids->>'deezer')) WHERE provider_ids ? 'deezer'"
    )
  end
end
