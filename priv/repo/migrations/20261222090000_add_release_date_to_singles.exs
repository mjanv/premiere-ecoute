defmodule PremiereEcoute.Repo.Migrations.AddReleaseDateToSingles do
  use Ecto.Migration

  def change do
    alter table(:singles) do
      add :release_date, :date
    end
  end
end
