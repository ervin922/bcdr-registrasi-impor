#!/usr/bin/env bash
# ============================================================
# BCDR Registrasi Dokumen Impor Internal
# Kelompok 3 - Enterprise Infrastructure
# PostgreSQL 18 - Initial application and replication roles
# ============================================================

(
    set -Eeuo pipefail

    echo "[INIT] Checking required secret files."

    for secret_file in \
        /run/secrets/app_password \
        /run/secrets/replication_password
    do
        if [[ ! -r "$secret_file" || ! -s "$secret_file" ]]; then
            echo "[ERROR] Required secret file is unavailable." >&2
            exit 1
        fi
    done

    echo "[INIT] Preparing PostgreSQL roles."

    psql \
        -X \
        --set=ON_ERROR_STOP=1 \
        --single-transaction \
        --username="$POSTGRES_USER" \
        --dbname="$POSTGRES_DB" \
        --file=- <<'SQL'

SET LOCAL password_encryption = 'scram-sha-256';

DO $roles$
DECLARE
    app_secret text;
    replication_secret text;
BEGIN
    app_secret := pg_read_file('/run/secrets/app_password');
    replication_secret := pg_read_file('/run/secrets/replication_password');

    IF app_secret IS NULL
       OR octet_length(app_secret) <> 64
       OR app_secret !~ '^[0-9a-f]{64}$' THEN
        RAISE EXCEPTION 'Invalid application secret format';
    END IF;

    IF replication_secret IS NULL
       OR octet_length(replication_secret) <> 64
       OR replication_secret !~ '^[0-9a-f]{64}$' THEN
        RAISE EXCEPTION 'Invalid replication secret format';
    END IF;

    IF app_secret = replication_secret THEN
        RAISE EXCEPTION 'Application and replication secrets must differ';
    END IF;

    CREATE ROLE app_user
        LOGIN
        NOSUPERUSER
        NOCREATEDB
        NOCREATEROLE
        NOINHERIT
        NOREPLICATION
        NOBYPASSRLS;

    CREATE ROLE replicator
        LOGIN
        NOSUPERUSER
        NOCREATEDB
        NOCREATEROLE
        NOINHERIT
        REPLICATION
        NOBYPASSRLS;

    BEGIN
        EXECUTE format(
            'ALTER ROLE app_user PASSWORD %L',
            app_secret
        );

        EXECUTE format(
            'ALTER ROLE replicator PASSWORD %L',
            replication_secret
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE EXCEPTION 'Role credential assignment failed';
    END;

    app_secret := NULL;
    replication_secret := NULL;
END;
$roles$;

GRANT CONNECT ON DATABASE registrasi_impor TO app_user;

GRANT USAGE ON SCHEMA public TO app_user;

SQL

    echo "[INIT] Application and replication roles initialized."
)
