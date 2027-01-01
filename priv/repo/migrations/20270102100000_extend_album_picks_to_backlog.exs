defmodule PremiereEcoute.Repo.Migrations.ExtendAlbumPicksToBacklog do
  use Ecto.Migration

  def up do
    alter table(:album_picks) do
      modify :album_id, :string, null: true, size: 255
      modify :name, :string, null: true, size: 500
      add :artist_id, :string
      add :release_date, :date
      add :release_precision, :string, null: false, default: "unknown"
      add :release_estimated, :boolean, null: false, default: false
      add :session_id, references(:listening_sessions, on_delete: :nilify_all)
    end

    create index(:album_picks, [:session_id])

    create unique_index(:album_picks, [:user_id, "lower(artist)", "lower(name)"],
             where: "album_id IS NULL AND name IS NOT NULL",
             name: :album_picks_waiting_index
           )

    flush()

    # What was listened to since it was added to the list
    execute("""
    UPDATE album_picks p SET session_id = (
      SELECT s.id FROM listening_sessions s JOIN albums a ON a.id = s.album_id
      WHERE s.user_id = p.user_id AND s.status = 'stopped' AND s.started_at >= p.inserted_at
        AND a.provider_ids->>'spotify' = p.album_id
      ORDER BY s.started_at DESC LIMIT 1
    )
    """)
  end

  def down do
    execute("DELETE FROM album_picks WHERE album_id IS NULL OR name IS NULL")

    drop index(:album_picks, [:user_id, "lower(artist)", "lower(name)"],
           name: :album_picks_waiting_index
         )

    alter table(:album_picks) do
      remove :artist_id
      remove :release_date
      remove :release_precision
      remove :release_estimated
      remove :session_id
      modify :album_id, :string, null: false, size: 255
      modify :name, :string, null: false, size: 500
    end
  end
end
