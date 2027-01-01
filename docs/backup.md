# Database Backup & Restore

This document covers backing up and restoring the production PostgreSQL database
(`premiere_ecoute_prod`) on the Digital Ocean droplet (`68.183.219.251`). See the
[deployment guide](deployment.md) for general deployment/infrastructure context.

## Automated Daily Backup (homelab)

> **Never upload a dump as a GitHub Actions artifact.** This repository is public: any signed-in
> GitHub user can download them.

A private machine outside Digital Ocean pulls the database every night:

1. It connects over SSH as `pebackup`, a droplet user whose key can only run
   `pg_dump -Fc premiere_ecoute_prod` and whose Postgres role is read-only.
2. It pipes the dump into [`age`](https://github.com/FiloSottile/age), so the plaintext never
   touches a disk. Only the public key is on that machine.
3. It keeps 30 days of `premiere_ecoute_YYYYMMDD_HHMMSS.dump.age` files.

The script, its systemd timer and its alert live in the private `homelab` repository. To allow a
new machine, copy `apps/digital_ocean/setup-backup-user.sh` to the droplet and run it as root with
the SSH public key of that machine. It replaces the previous key.

Keep these outside both the droplet and the homelab, in two places:

- the `age` private key: without it, no backup can be read;
- `POSTGRES_ENCRYPTION_KEY`: without it, the Twitch and Spotify tokens of a restored database are
  unreadable.

Podcast audio and covers are in SeaweedFS and are not included: see
`apps/digital_ocean/seaweedfs-backup.sh`.

## Testing a backup

Restore it in a scratch database, on a machine with the same major version of Postgres as
production and the `age` private key:

```bash
createdb pe_restore_test
age -d -i age-private-key.txt premiere_ecoute_*.dump.age | pg_restore --no-owner --no-acl --exit-on-error -d pe_restore_test
psql pe_restore_test -c 'SELECT count(*) FROM users'
dropdb pe_restore_test
```

## Restoring production from the automated backup

> **Destructive operation.** This drops and recreates the entire production database before
> restoring. Only run this deliberately, when you actually need to restore.

**1. Decrypt the dump and copy it to the droplet:**

```bash
age -d -i age-private-key.txt premiere_ecoute_YYYYMMDD_HHMMSS.dump.age \
  | ssh root@68.183.219.251 'umask 077; cat > /tmp/restore.dump'
```

**2. Stop the app, drop/recreate the database, restore, restart:**

```bash
ssh root@68.183.219.251 'systemctl stop premiere-ecoute && \
  sudo -u postgres dropdb premiere_ecoute_prod && \
  sudo -u postgres createdb premiere_ecoute_prod && \
  sudo -u postgres pg_restore -d premiere_ecoute_prod < /tmp/restore.dump && \
  systemctl start premiere-ecoute'
```

**3. Clean up the remote temp file and verify:**

```bash
ssh root@68.183.219.251 'rm -f /tmp/restore.dump'
ssh root@68.183.219.251 'systemctl status premiere-ecoute --no-pager'
```

Note: this dump is produced with `pg_dump -Fc` (custom format), so it must be restored with
`pg_restore` — not `psql`. That's different from the manual `backup.sh`/`restore.sh` scripts
below, which use plain SQL and `psql`.

## Manual Backup (script)

Using the provided backup script:

```bash
cd apps/digital_ocean
./backup.sh
```

This creates a timestamped backup in `backups/premiere_ecoute_prod_YYYYMMDD_HHMMSS.sql.gz`.

Or manually:

```bash
ssh root@68.183.219.251 'sudo -u postgres pg_dump premiere_ecoute_prod | gzip' > backup_$(date +%Y%m%d_%H%M%S).sql.gz
```

## Manual Restore (script)

Using the provided restore script:

```bash
cd apps/digital_ocean
./restore.sh backups/premiere_ecoute_prod_YYYYMMDD_HHMMSS.sql.gz
```

Or manually:

```bash
scp backup.sql.gz root@68.183.219.251:/tmp/
ssh root@68.183.219.251 'systemctl stop premiere-ecoute && \
  sudo -u postgres dropdb premiere_ecoute_prod && \
  sudo -u postgres createdb premiere_ecoute_prod && \
  gunzip -c /tmp/backup.sql.gz | sudo -u postgres psql premiere_ecoute_prod && \
  systemctl start premiere-ecoute'
```
