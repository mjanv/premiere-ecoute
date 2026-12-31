defmodule PremiereEcoute.Repo.Migrations.AllowKofiDonations do
  use Ecto.Migration

  def up do
    drop constraint(:donations, :provider_must_be_valid)

    create constraint(:donations, :provider_must_be_valid,
             check: "provider IN ('buymeacoffee', 'kofi')"
           )
  end

  # Fails while Ko-fi donations exist, rather than deleting them
  def down do
    drop constraint(:donations, :provider_must_be_valid)
    create constraint(:donations, :provider_must_be_valid, check: "provider IN ('buymeacoffee')")
  end
end
