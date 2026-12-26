#!/usr/bin/env bash
# Dibaca melalui stdin oleh bash -s. Stdout hanya berisi SQL.
set -euo pipefail
export PGUSER=backup_user PGDATABASE=registrasi_impor PGHOST=/var/run/postgresql
export PGCONNECT_TIMEOUT=5 PGOPTIONS='-c statement_timeout=120000 -c timezone=Asia/Jakarta'
coproc SESSION { psql -X -w -qAt -v ON_ERROR_STOP=1; }
infd=${SESSION[1]}
outfd=${SESSION[0]}
session_pid=$!
exec 7>&"$infd" 8<&"$outfd"
cat >&7 <<'SQL'
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SELECT pg_export_snapshot(),pg_is_in_recovery(),to_char(statement_timestamp() AT TIME ZONE 'Asia/Jakarta','YYYY-MM-DD HH24:MI:SS.MS');
SELECT count(*),coalesce(string_agg(id_transaksi::text||':'||encode(sha256(convert_to(to_jsonb(t)::text,'UTF8')),'hex'),',' ORDER BY id_transaksi),'') FROM public.registrasi_dokumen t;
SQL
IFS='|' read -r -t 25 snap recovery stamp <&8
[[ $recovery == f && $snap =~ ^[0-9A-Fa-f-]+$ ]]
IFS='|' read -r -t 25 n rows <&8
[[ $n =~ ^[0-9]+$ ]]
printf 'BCDR61|%s|%s|%s\n' "$stamp" "$n" "$rows" >&2
pg_dump -w --format=plain --encoding=UTF8 --no-owner --no-privileges --strict-names --table=public.registrasi_dokumen --snapshot="$snap" --lock-wait-timeout=10s
printf 'ROLLBACK;\n\\q\n' >&7
wait "$session_pid"
