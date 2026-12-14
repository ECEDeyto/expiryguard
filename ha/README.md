# High availability: primary and standby with streaming replication

Two PostgreSQL servers: the **primary** takes reads and writes; the **standby** is a read-only copy that receives every change
from the primary's write-ahead log (WAL) as it happens. If the primary fails, the standby is **promoted** and becomes the new primary.
The web app lists both servers in `DB_HOSTS` and always uses the one that is not in recovery (`server/db.js`), so it reconnects by itself.

The scripts use `bash` and the PostgreSQL command-line tools. On Windows use WSL or Git Bash (or run the commands inside them by hand).
They were tested on Ubuntu with PostgreSQL 16, with both servers on one computer (ports 5432 and 5433). On Windows, open Git Bash **as administrator** (step 1 edits `pg_hba.conf` inside Program Files), add PostgreSQL's `bin` folder to `PATH`, and restart the primary from Services (`postgresql-x64-16`). These scripts were not run on Windows by the author, so check each step's output. With two computers, set `PRIMARY_HOST` and `STANDBY_HOST`.

## Steps

```bash
export PGPASSWORD=<postgres superuser password>      # settings are in ha/config.sh and can be overridden

# 1. On the primary (as the OS user that owns PostgreSQL). Then restart the primary once.
bash ha/01_configure_primary.sh

# 2. On the standby. Copies the primary with pg_basebackup and starts it as a read-only standby.
bash ha/02_create_standby.sh

# 3. Monitor: connection state, replication lag, and the same row counts on both servers.
bash ha/03_check_replication.sh

# 4. Failure simulation: crash the primary, promote the standby, check that writes work.
PRIMARY_STOP_CMD='pg_ctl -D <primary data folder> stop -m immediate' bash ha/04_failover_demo.sh
```

Start the web app with `DB_HOSTS=primary-host:5432,standby-host:5433` in `.env`. After the failover the next request finds the new primary.

## What to explain at the presentation

* **Streaming replication:** the standby connects to the primary (`primary_conninfo`, written by `pg_basebackup -R`) and replays the WAL continuously. A replication slot (`standby1`) makes the primary keep the WAL the standby has not received yet.
* **Monitoring:** on the primary, `SELECT * FROM pg_stat_replication` shows the standby, its state (`streaming`) and the lag. On the standby, `pg_is_in_recovery()` is `true` and `pg_stat_wal_receiver` shows what it received.
* **Replication is asynchronous** here: a few of the very latest commits can be lost if the primary dies at that exact moment. Synchronous replication (`synchronous_standby_names`) removes that risk but makes every commit wait for the standby.
* **Failover:** promotion (`pg_ctl promote`) ends recovery and makes the standby writable. It is done by hand in this project. Tools such as Patroni or repmgr can detect the failure and do it automatically.
* **After a failover:** the old primary must not be started as a second primary. Rebuild it as a new standby of the new primary (with `pg_basebackup` or `pg_rewind`).
* **Application connectivity:** `server/db.js` tries each host in `DB_HOSTS`, keeps the first that answers `pg_is_in_recovery() = false`, and on a connection error looks again and retries once.
