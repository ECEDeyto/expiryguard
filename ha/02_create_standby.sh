#!/usr/bin/env bash
# Run on the STANDBY server. Copies the primary with pg_basebackup and starts it as a read-only standby.
set -euo pipefail
source "$(dirname "$0")/config.sh"
[ -e "$STANDBY_DIR/PG_VERSION" ] && { echo "$STANDBY_DIR already holds a cluster. Remove it first."; exit 1; }
mkdir -p "$STANDBY_DIR" && chmod 700 "$STANDBY_DIR"
# -R writes standby.signal and primary_conninfo, so the copy starts as a standby. -C -S creates a replication slot
# on the primary so it keeps the WAL the standby still needs.
PGPASSWORD=$REPL_PASSWORD "$PGBIN/pg_basebackup" -h "$PRIMARY_HOST" -p "$PRIMARY_PORT" -U "$REPL_USER" -D "$STANDBY_DIR" -X stream -R -C -S standby1 -P
cat >> "$STANDBY_DIR/postgresql.auto.conf" <<CONF
port = $STANDBY_PORT
hot_standby = on
listen_addresses = '*'
CONF
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) ;; *) echo "unix_socket_directories = '$STANDBY_DIR'" >> "$STANDBY_DIR/postgresql.auto.conf";; esac   # Windows has no Unix sockets
# Some installs (for example Debian/Ubuntu packages) keep the config files outside the data folder, so pg_basebackup does not copy them.
[ -e "$STANDBY_DIR/postgresql.conf" ] || touch "$STANDBY_DIR/postgresql.conf"
[ -e "$STANDBY_DIR/pg_ident.conf" ] || touch "$STANDBY_DIR/pg_ident.conf"
[ -e "$STANDBY_DIR/pg_hba.conf" ] || printf '%s\n' 'local all all peer' 'host all all 0.0.0.0/0 scram-sha-256' 'host replication all 0.0.0.0/0 scram-sha-256' > "$STANDBY_DIR/pg_hba.conf"
"$PGBIN/pg_ctl" -D "$STANDBY_DIR" -l "$STANDBY_DIR/standby.log" -w start
echo "Standby running on port $STANDBY_PORT."
