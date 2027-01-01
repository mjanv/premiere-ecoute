defmodule PremiereEcoute.Repo.Migrations.AddNameToCollectionSessions do
  use Ecto.Migration

  def change do
    alter table(:collection_sessions) do
      add :name, :string
    end
  end
end
