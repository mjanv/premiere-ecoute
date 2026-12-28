defmodule PremiereEcoute.Repo.Migrations.CreateWrappedDrafts do
  use Ecto.Migration

  def change do
    create table(:wrapped_drafts) do
      add :viewer_id, :string, null: false
      add :year, :integer, null: false
      add :cards, {:array, :map}, null: false, default: []
      add :version, :integer, null: false
      add :computed_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:wrapped_drafts, [:viewer_id, :year])
  end
end
