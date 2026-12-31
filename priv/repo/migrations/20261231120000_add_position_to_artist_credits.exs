defmodule PremiereEcoute.Repo.Migrations.AddPositionToArtistCredits do
  use Ecto.Migration

  # The rows are in the order the provider credits the artists. The table is rewritten in that order, which numbers the existing ones.
  def change do
    for table <- [:album_artists, :single_artists] do
      alter table(table) do
        add :position, :bigserial, null: false
      end
    end
  end
end
