defmodule PremiereEcoute.Repo.Migrations.AddSearchedAtToAlbumPicks do
  use Ecto.Migration

  def change do
    alter table(:album_picks) do
      add :searched_at, :utc_datetime
    end
  end
end
