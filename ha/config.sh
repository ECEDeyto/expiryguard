# Settings shared by the HA scripts. Override any of them with environment variables.
export PGBIN=${PGBIN:-$(pg_config --bindir 2>/dev/null || dirname "$(command -v pg_basebackup)")}          # folder with pg_basebackup, pg_ctl, psql
export PRIMARY_HOST=${PRIMARY_HOST:-127.0.0.1}
export PRIMARY_PORT=${PRIMARY_PORT:-5432}
export STANDBY_HOST=${STANDBY_HOST:-127.0.0.1}
export STANDBY_PORT=${STANDBY_PORT:-5433}
export STANDBY_DIR=${STANDBY_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/data/standby}   # new folder for the standby's files
export PGUSER=${PGUSER:-postgres}                                         # superuser on the primary
export PGPASSWORD=${PGPASSWORD:-postgres}
export REPL_USER=${REPL_USER:-replicator}
export REPL_PASSWORD=${REPL_PASSWORD:-repl_change_me}
