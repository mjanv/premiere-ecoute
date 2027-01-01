defmodule PremiereEcoute.Repo.Migrations.AskReleaseDateOfAlbumPicks do
  use Ecto.Migration

  # Those that the previous migration did not find here are read on Spotify, once the application runs
  def up do
    execute("""
    INSERT INTO oban.oban_jobs (worker, queue, args, max_attempts)
    SELECT 'PremiereEcoute.Sessions.Backlog.Workers.FillReleaseDate', 'spotify', jsonb_build_object('user_id', user_id, 'entry_id', id), 5
    FROM album_picks WHERE album_id IS NOT NULL AND release_date IS NULL
    """)
  end

  def down, do: :ok
end
