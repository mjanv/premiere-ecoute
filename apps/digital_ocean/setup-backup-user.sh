#!/bin/bash
# Lets one SSH key read the production database, and nothing else.
# Run as root on the droplet: ./setup-backup-user.sh "ssh-ed25519 AAAA... comment"
set -euo pipefail

KEY="${1:?Usage: $0 \"<ssh public key>\"}"
[[ "$KEY" == ssh-ed25519\ * && "$KEY" != *$'\n'* ]] || { echo "Expected one ssh-ed25519 public key" >&2; exit 1; }

DB_NAME="premiere_ecoute_prod"
BACKUP_USER="pebackup"
BACKUP_HOME="/home/${BACKUP_USER}"

id "$BACKUP_USER" &>/dev/null || adduser --quiet --system --group --shell /bin/sh --home "$BACKUP_HOME" "$BACKUP_USER"

# Same name as the system user: Postgres authenticates it locally (peer), without a password.
sudo -u postgres psql -v ON_ERROR_STOP=1 -q <<SQL
SELECT 'CREATE ROLE ${BACKUP_USER} LOGIN' WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = '${BACKUP_USER}') \gexec
GRANT pg_read_all_data TO ${BACKUP_USER};
SQL

# Owned by root, so the backup user cannot lift its own restriction.
install -d -m 755 -o root -g root "${BACKUP_HOME}/.ssh"
echo "restrict,command=\"pg_dump -Fc ${DB_NAME}\" ${KEY}" > "${BACKUP_HOME}/.ssh/authorized_keys"
chmod 644 "${BACKUP_HOME}/.ssh/authorized_keys"

echo "Done: this key can only run pg_dump on ${DB_NAME}."
