defmodule PremiereEcoute.Repo.Migrations.AddPlanningToAlbumPicks do
  use Ecto.Migration

  def change do
    alter table(:album_picks) do
      add :planned_on, :date
      add :position, :integer, null: false, default: 0
    end

    create index(:album_picks, [:planned_on], where: "planned_on IS NOT NULL")
  end
end
