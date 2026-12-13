#!/usr/bin/env bash
# Simulates a primary failure and promotes the standby. Needs PRIMARY_STOP_CMD, the command that stops (crashes) the primary, e.g.
#   PRIMARY_STOP_CMD='pg_ctl -D /var/lib/postgresql/16/main stop -m immediate'      (Ubuntu: pg_ctlcluster 16 main stop -m immediate)
set -euo pipefail
source "$(dirname "$0")/config.sh"
: "${PRIMARY_STOP_CMD:?Set PRIMARY_STOP_CMD to the command that stops the primary}"
echo "1) Before the failure:"; "$(dirname "$0")/03_check_replication.sh"
echo; echo "2) Crashing the primary..."; eval "$PRIMARY_STOP_CMD"; sleep 2
"$PGBIN/pg_isready" -h "$PRIMARY_HOST" -p "$PRIMARY_PORT" || echo "   -> the primary no longer answers (simulated failure)"
echo; echo "3) Promoting the standby..."; "$PGBIN/pg_ctl" -D "$STANDBY_DIR" -w promote
sleep 1; "$PGBIN/psql" -h "$STANDBY_HOST" -p "$STANDBY_PORT" -d postgres -At -c "SELECT 'standby is now a primary? ' || NOT pg_is_in_recovery()"
echo; echo "4) The web app finds the new primary by itself when DB_HOSTS lists both servers (see server/db.js)."
echo "   The new primary accepts writes:"; "$PGBIN/psql" -h "$STANDBY_HOST" -p "$STANDBY_PORT" -d expiryguard -At -c "SELECT count(*) || ' batches readable and the database is writable: ' || NOT pg_is_in_recovery() FROM stock_batches"
