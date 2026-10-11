defmodule PremiereEcoute.Repo.Migrations.RestrictListeningSessionsPlaylistFk do
  use Ecto.Migration

  def up do
    drop constraint(:listening_sessions, "listening_sessions_playlist_id_fkey")

    alter table(:listening_sessions) do
      modify :playlist_id, references(:playlists, on_delete: :restrict)
    end
  end

  def down do
    drop constraint(:listening_sessions, "listening_sessions_playlist_id_fkey")

    alter table(:listening_sessions) do
      modify :playlist_id, references(:playlists, on_delete: :delete_all)
    end
  end
end
