defmodule PremiereEcoute.Repo.Migrations.CreateAwards do
  use Ecto.Migration

  def change do
    create table(:awards) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :year, :integer, null: false
      add :title, :string, null: false
      add :status, :string, null: false, default: "draft"
      add :top_n, :integer, null: false, default: 5
      add :closes_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:awards, [:user_id, :year])

    create table(:award_nominees) do
      add :award_id, references(:awards, on_delete: :delete_all), null: false
      add :album_id, references(:albums, on_delete: :nilify_all)
      add :session_id, references(:listening_sessions, on_delete: :nilify_all)
      add :source, :string, null: false
      add :spotify_id, :string
      add :name, :string, null: false
      add :artist, :string, null: false
      add :cover_url, :string
      add :viewer_score, :float

      timestamps(type: :utc_datetime)
    end

    create index(:award_nominees, [:award_id])
    create unique_index(:award_nominees, [:award_id, :album_id])
    create unique_index(:award_nominees, [:award_id, :spotify_id])

    create table(:award_ballots) do
      add :award_id, references(:awards, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :picks, {:array, :bigint}, null: false, default: []

      timestamps(type: :utc_datetime)
    end

    create unique_index(:award_ballots, [:award_id, :user_id])
  end
end
