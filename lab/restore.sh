#!/usr/bin/env bash
set -euo pipefail
export PGHOST=/var/run/postgresql PGDATABASE=registrasi_impor_restore PGUSER=restore_user
export PGCONNECT_TIMEOUT=5 PGOPTIONS='-c statement_timeout=120000 -c timezone=Asia/Jakarta'
PGPASSWORD=$(cat /run/secrets/lab_restore)
export PGPASSWORD
guard="SELECT 1 / (current_database()='registrasi_impor_restore' AND current_user='restore_user' AND NOT pg_is_in_recovery() AND NOT EXISTS (SELECT FROM pg_class WHERE relnamespace='public'::regnamespace) AND NOT EXISTS (SELECT FROM pg_namespace WHERE nspname !~ '^pg_' AND nspname NOT IN ('public','information_schema')))::int;"
if [[ ${1:-} == check ]]; then
 psql -X -w -qAt -v ON_ERROR_STOP=1 -c "$guard"
 exit
fi
[[ ${1:-} == apply ]]
psql -X -w -qAt -v ON_ERROR_STOP=1 --single-transaction -c "$guard" -f - >/dev/null
psql -X -w -qAt -v ON_ERROR_STOP=1 <<'SQL'
SELECT count(*),coalesce(string_agg(id_transaksi::text||':'||encode(sha256(convert_to(to_jsonb(t)::text,'UTF8')),'hex'),',' ORDER BY id_transaksi),'') FROM public.registrasi_dokumen t;
SQL
