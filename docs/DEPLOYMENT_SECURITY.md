# Production infrastructure and Docker security

This guide describes the production-oriented container configuration in this repository. It is a deployment template, not evidence that a production host, DNS zone, TLS certificate, firewall, or backup system has already been configured.

## Container controls

The backend image:

- Builds with the Rust version pinned in `rust-toolchain.toml`.
- Uses a separate Debian slim runtime stage and does not include the Rust toolchain.
- Runs as numeric UID/GID `10001:10001`, not root.
- Keeps the application binary and entrypoint root-owned and non-writable by the application user.
- Provides a dedicated writable media directory at `/var/lib/suki/vendor-images`.
- Uses the real `GET /api/health` endpoint for its Docker health check. This endpoint executes `SELECT 1` against MariaDB.
- Reads supported secret values from mounted files through the `*_FILE` variables in `docker/entrypoint.sh`.

The container image does not contain a database, reverse proxy, TLS certificate, or production credentials.

## Production Compose deployment

Use `docker-compose.production.yml` only after setting the values in `.env.production`. The example file contains paths and placeholders, not usable credentials.

1. Copy the example and create secret files outside source control:

   ```sh
   cp .env.production.example .env.production
   umask 077
   mkdir -p .secrets
   chmod 0700 .secrets

   db_password=$(openssl rand -hex 32)
   openssl rand -hex 32 > .secrets/database_root_password
   printf '%s' "$db_password" > .secrets/database_password
   printf 'mysql://suki:%s@database:3306/suki' "$db_password" > .secrets/database_url
   unset db_password

   openssl rand -hex 32 > .secrets/integrity_key
   openssl rand -hex 32 > .secrets/data_encryption_key
   openssl rand -hex 32 > .secrets/session_signing_key
   # Create these three files using the credentials from the provider consoles.
   # Do not paste provider credentials into shell history or commit them.
   install -m 0600 /dev/null .secrets/google_maps_api_key
   install -m 0600 /dev/null .secrets/r2_access_key_id
   install -m 0600 /dev/null .secrets/r2_secret_access_key

   # Standalone Compose bind-mounts local secret files; allow container UID 10001 to read.
   # The parent directory remains inaccessible to other host users.
   chmod 0444 .secrets/*
   ```

2. Edit `.env.production`:
   - Replace `SUKI_IMAGE` with the immutable GHCR image digest produced by a successful release.
   - Replace `MARIADB_IMAGE` with an approved MariaDB 11.8 image digest.
   - Set `APP_ORIGIN` to the exact public HTTPS origin, without a trailing slash or path.
   - Set `ADMIN_EMAILS` to the intended comma-separated administrator allowlist.
   - Set the R2 account ID, public bucket, private bucket, and HTTPS media origin.
   - Confirm every secret-file path points to the file created above.
   - Add the Google Routes API key and R2 credentials to their secret files using a secure editor.

3. Validate the rendered Compose configuration and start the stack:

   ```sh
   docker compose --env-file .env.production -f docker-compose.production.yml config
   docker compose --env-file .env.production -f docker-compose.production.yml up -d
   docker compose --env-file .env.production -f docker-compose.production.yml ps
   ```

4. Verify the deployed endpoint through the HTTPS reverse proxy:

   ```sh
   curl --fail --silent https://YOUR_API_HOST/api/health
   ```

Do not commit `.env.production`, `.secrets/`, secret values, or production database dumps. The `.secrets/` directory is created with mode `0700`; its files are mode `0444` so the non-root container UID can read Compose's file-backed secret mounts. On standalone Docker Compose these local secrets are read-only bind mounts, not Swarm-managed encrypted secrets. Keep the parent directory restricted to the deployment account, protect the host and its backups, and prefer an orchestrator-managed secret store where available. The Docker build context excludes environment files, key files, and backup directories; keep secrets outside the repository regardless.

### Network boundaries

The Compose template deliberately:

- Publishes the API only on host loopback (`127.0.0.1`), for a host-based reverse proxy.
- Does not publish the MariaDB port.
- Places MariaDB on an internal-only network.
- Gives the API a separate egress network for external integrations such as Google Routes and Cloudflare R2.
- Does not attach the database to the egress network.

Do not change the API port binding to `0.0.0.0` on the host. If the reverse proxy runs in another container, design an explicit shared proxy network and keep the database network private; do not expose MariaDB to that proxy network.

### TLS and reverse proxy

TLS termination is intentionally outside the application image. Configure the host reverse proxy (Caddy, Nginx, or an equivalent managed ingress) to:

- Accept public traffic only over HTTPS and redirect HTTP to HTTPS.
- Forward requests to `http://127.0.0.1:8080`.
- Preserve the original `Host` header and support WebSocket upgrade requests for the realtime endpoints.
- Renew certificates automatically and alert on renewal failures.
- Apply appropriate request, connection, upload, and timeout limits at ingress.
- Keep the API's `APP_ORIGIN` equal to the browser-facing HTTPS origin and keep `COOKIE_SECURE=true`.

The repository cannot verify DNS, certificate issuance, proxy headers, firewall rules, or external ingress configuration. Verify those on the actual production host before launch.

### Secrets and key custody

The Compose template mounts the database password, database URL, integrity key, data-encryption key, and session-signing key as read-only Docker secrets. The entrypoint reads them at container startup without putting their values in the image or Docker build arguments.

Keep independent, access-controlled recovery copies of the three application keys. A lost integrity or encryption key can make existing protected records unverifiable or unreadable; replacing a key is not a routine redeployment. Restrict access to the host secret files and ensure they are included in the separately controlled key-recovery procedure.

The production Compose template requires the Google Routes key and R2 credentials as mounted secrets. Supply the non-secret R2 account ID, public bucket, private bucket, and HTTPS public-domain settings separately. The private R2 bucket must remain private and must not have a public custom domain. Restrict the Google key to the Routes API and the intended deployment egress identity.

### Database privileges and migration constraint

The API currently runs SQLx migrations during startup using `DATABASE_URL`. Therefore, the Compose template's application database user must currently have the privileges required by both migrations and normal application queries. A distinct least-privilege runtime account is **not** implemented by this infrastructure change. Do not claim migration/runtime privilege separation until the application has a separately controlled migration step and a runtime-only connection.

Before production, grant the application user access only to the Suki database, never global database privileges. MariaDB must remain reachable only on the private Compose network. Back up the database before schema changes.

### Persistent data

The Compose template declares named volumes for MariaDB data and the local media directory. Do not use ephemeral container writable layers for persistent application data.

Suki currently stores newly uploaded product/avatar media in R2 when configured; the local media directory is a fallback read location for existing local files. Back up and restore the database and any object-storage data under separate procedures. A Docker volume is persistent across container replacement, but it is not a backup.

## Vulnerability scanning

The `Container security` GitHub Actions workflow builds the backend image and runs Trivy against operating-system and application-library vulnerabilities. Findings rated HIGH or CRITICAL with an available fix fail the workflow. Unfixed findings are reported but do not fail this gate. Review scanner output and update the base image or dependencies through normal reviewed changes.

## Deployment and rollback

Before every production release:

1. Record the currently deployed immutable API image digest and MariaDB image digest.
2. Take a database backup and verify that it can be restored to a separate database or host.
3. Confirm the integrity, encryption, and session keys are backed up and available to the recovery operator.
4. Confirm the media/object-storage recovery point and current secret-file permissions.
5. Deploy the new immutable API image and wait for the Docker health check.
6. Verify `GET /api/health` through the public HTTPS endpoint and perform authenticated smoke tests.
7. Check application logs and database health before reopening normal traffic.

For rollback, redeploy the previously recorded API image digest. Do not assume an older binary is compatible with a database after a newer startup migration has run. Check migration compatibility first. If the schema or data migration is not backward-compatible, keep traffic stopped and restore the pre-deployment database backup into a separate clean database, then reconcile writes and media created after that backup before switching back. Never run `docker compose down -v` as a rollback step; it deletes named persistent volumes.

A successful image build or container health check does not prove that production TLS, firewall policy, database isolation, backups, key recovery, or rollback has been tested. Record those verifications separately with evidence from the production environment.
