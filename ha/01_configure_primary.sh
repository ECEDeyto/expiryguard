#!/usr/bin/env bash
# Run on the PRIMARY server as the operating-system user that owns PostgreSQL (usually "postgres").
# Prepares the primary for streaming replication: replication login, access rule, and WAL settings.
set -euo pipefail
source "$(dirname "$0")/config.sh"
P="$PGBIN/psql -h $PRIMARY_HOST -p $PRIMARY_PORT -d postgres -v ON_ERROR_STOP=1 -At"
$P -c "DO \$\$ BEGIN IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='$REPL_USER') THEN CREATE ROLE $REPL_USER REPLICATION LOGIN PASSWORD '$REPL_PASSWORD'; END IF; END \$\$"
$P -c "ALTER SYSTEM SET wal_level = 'replica'" -c "ALTER SYSTEM SET max_wal_senders = 10" -c "ALTER SYSTEM SET max_replication_slots = 10" \
   -c "ALTER SYSTEM SET wal_keep_size = '256MB'" -c "ALTER SYSTEM SET listen_addresses = '*'"
HBA=$($P -c "SHOW hba_file")
grep -q "replication $REPL_USER" "$HBA" || echo "host replication $REPL_USER 0.0.0.0/0 scram-sha-256" >> "$HBA"   # allow the standby to stream WAL
echo "Settings saved. RESTART the primary once (listen_addresses and wal settings need a restart), then run 02_create_standby.sh."
