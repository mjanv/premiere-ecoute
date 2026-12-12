defmodule PremiereEcoute.Repo.Migrations.CreateAgendaSales do
  use Ecto.Migration

  def change do
    create table(:sales) do
      add :user_id, references(:users, on_delete: :nilify_all)
      add :timezone, :string, null: false
      add :deleted_at, :utc_datetime
      add :artists, :jsonb, null: false, default: "[]"
      add :shows, :jsonb, null: false, default: "[]"
      add :phases, :jsonb, null: false, default: "[]"

      timestamps(type: :utc_datetime)
    end

    create index(:sales, [:user_id])
    create index(:sales, [:shows], using: :gin)
  end
end
