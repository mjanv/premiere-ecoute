defmodule PremiereEcoute.Repo.Migrations.FixSelfRegisteredOauthClientGrants do
  use Ecto.Migration

  # Clients registered before this change kept Boruta's default grants: public ones could not
  # refresh their tokens. Every client so far was self-registered through POST /oauth/register.
  def up do
    execute """
    UPDATE oauth_clients
    SET supported_grant_types = ARRAY['authorization_code', 'refresh_token']::varchar[],
        public_refresh_token = pkce
    """
  end

  def down, do: :ok
end
