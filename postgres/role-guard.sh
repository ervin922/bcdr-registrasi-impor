#!/bin/bash
set -euo pipefail
export LC_ALL=C
test "$PGDATA" = /var/lib/postgresql/18/docker
case "$BCDR_NODE" in
    a) peer=b ;;
    b) peer=a ;;
    *) exit 1 ;;
esac
test ! -e "$PGDATA/postmaster.pid"
test ! -e "$PGDATA/recovery.signal"
grep -qx 18 "$PGDATA/PG_VERSION"
control=$(gosu postgres pg_controldata "$PGDATA")
cluster=$(awk '/^Database system identifier:/ {print $NF}' <<< "$control")
checkpoint=$(awk '/^Latest checkpoint.s TimeLineID:/ {print $NF}' <<< "$control")
[[ "$cluster" =~ ^[1-9][0-9]*$ ]]
[[ "$checkpoint" =~ ^[1-9][0-9]*$ ]]
mapfile -t records < /run/roles/current
test "${#records[@]}" -eq 1
[[ "${records[0]}" =~ ^[ab]\ bcdr-registrasi-impor_pg_a_data(_[0-9a-f]{32})?\ bcdr-registrasi-impor_pg_b_data(_[0-9a-f]{32})?\ [1-9][0-9]*\ [1-9][0-9]*$ ]]
read -r primary a b expected timeline <<< "${records[0]}"
test "$cluster" = "$expected"
test "$checkpoint" = "$timeline"
test "${!BCDR_NODE}" = "$BCDR_VOLUME"
test "$(cat /var/lib/postgresql/.bcdr-volume)" = "$BCDR_VOLUME"
args=(-D "$PGDATA" -c config_file=/etc/postgresql/postgresql.conf
      -c hba_file=/etc/postgresql/pg_hba.conf -c 'listen_addresses=*')
if [[ "$primary" = "$BCDR_NODE" ]]; then
    test ! -e "$PGDATA/standby.signal"
    args+=(-c primary_conninfo=)
else
    test -f "$PGDATA/standby.signal"
    grep -Eq '^[0-9a-f]{64}$' /run/secrets/replication_password
    umask 077
    { printf 'postgres-%s:5432:replication:replicator:' "$peer"; cat /run/secrets/replication_password; printf '\n'; } > /run/bcdr/pgpass
    chown postgres:postgres /run/bcdr/pgpass
    chmod 0600 /run/bcdr/pgpass
    args+=(-c "primary_conninfo=host=postgres-$peer port=5432 user=replicator application_name=postgres-$BCDR_NODE passfile=/run/bcdr/pgpass connect_timeout=5")
fi
exec gosu postgres postgres "${args[@]}"
