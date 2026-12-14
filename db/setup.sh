#!/usr/bin/env bash
# Builds the whole database. Needs: psql, and a PostgreSQL superuser (default: postgres).
# Usage:  PGHOST=localhost PGPORT=5432 PGUSER=postgres PGPASSWORD=... ./db/setup.sh
set -euo pipefail
cd "$(dirname "$0")"
SU="psql -v ON_ERROR_STOP=1 -q"
ADM="psql -v ON_ERROR_STOP=1 -q -U eg_admin -d expiryguard"
export PGUSER=${PGUSER:-postgres}
export PGOPTIONS="-c client_min_messages=error"
$SU -d postgres -f 00_roles.sql
$SU -d postgres -c "DROP DATABASE IF EXISTS expiryguard" -c "CREATE DATABASE expiryguard OWNER eg_admin"
PGPASSWORD=admin_change_me $ADM -f 01_schema.sql -f 02_functions.sql -f 03_procedures.sql -f 04_triggers.sql
$SU -d expiryguard -f 07_seed_generate_series.sql        # the 1,000,000-row load (about 1 minute)
PGPASSWORD=admin_change_me $ADM -f 05_indexes.sql -f 06_security.sql -f 08_change_password.sql
echo "Database ready. Demo logins: owner / ChangeMe123 and employee / ChangeMe123"
