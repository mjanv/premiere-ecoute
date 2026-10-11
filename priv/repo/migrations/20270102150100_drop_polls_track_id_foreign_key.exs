defmodule PremiereEcoute.Repo.Migrations.DropPollsTrackIdForeignKey do
  use Ecto.Migration

  # polls.track_id is polymorphic like votes.track_id: it holds an album_tracks.id
  # for album/playlist sessions and a singles.id for free-mode sessions.
  def up do
    drop constraint(:polls, "polls_track_id_fkey")
  end

  def down do
    alter table(:polls) do
      modify :track_id, references(:album_tracks, on_delete: :delete_all), null: false
    end
  end
end
