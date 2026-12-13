#!/usr/bin/env bash
# Shows that the two servers are in sync. Safe to run at any time, before and after the failover.
source "$(dirname "$0")/config.sh"
q() { "$PGBIN/psql" -h "$1" -p "$2" -d "${3:-postgres}" -At -c "$4" 2>&1; }
echo "== Primary ($PRIMARY_HOST:$PRIMARY_PORT)"
q $PRIMARY_HOST $PRIMARY_PORT postgres "SELECT 'in recovery (standby)? ' || pg_is_in_recovery()"
q $PRIMARY_HOST $PRIMARY_PORT postgres "SELECT 'standby connected: ' || application_name || ', state ' || state || ', sync ' || sync_state || ', replay lag ' || coalesce(replay_lag::text, '0') FROM pg_stat_replication"
q $PRIMARY_HOST $PRIMARY_PORT postgres "SELECT 'WAL position: ' || pg_current_wal_lsn()" | grep -v "ERROR\|could not" 
echo "== Standby ($STANDBY_HOST:$STANDBY_PORT)"
q $STANDBY_HOST $STANDBY_PORT postgres "SELECT 'in recovery (standby)? ' || pg_is_in_recovery()"
q $STANDBY_HOST $STANDBY_PORT postgres "SELECT 'WAL received: ' || pg_last_wal_receive_lsn() || ', replayed: ' || pg_last_wal_replay_lsn() || ', behind by ' || coalesce(now() - pg_last_xact_replay_timestamp(), interval '0') FROM pg_stat_wal_receiver"
echo "== Data check (the same on both servers when they are in sync)"
for h in "$PRIMARY_HOST $PRIMARY_PORT" "$STANDBY_HOST $STANDBY_PORT"; do set -- $h; echo "$1:$2 -> $(q $1 $2 expiryguard "SELECT count(*) || ' batches, newest batch id ' || max(batch_id) FROM stock_batches")"; done
