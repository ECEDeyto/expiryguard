# ExpiryGuard: High Availability with two laptops

For the Database Administration subject only. It follows the Week 14 lab: **Laptop 1 is the primary** (it already has the ExpiryGuard database), **Laptop 2 is the standby** (a live copy). In the demo you stop PostgreSQL on Laptop 1 and promote Laptop 2.

If anything here differs from the professor's lab page, follow the lab page. This guide has not been tested on two Windows laptops, so do the setup **before** Dec 16, not that morning.

Replace these placeholders everywhere:

| Placeholder | Meaning | Example |
|---|---|---|
| `LAPTOP1_IP` | IPv4 address of Laptop 1 | 192.168.1.10 |
| `LAPTOP2_IP` | IPv4 address of Laptop 2 | 192.168.1.20 |
| `repl123` | A throwaway password for the replication user | choose your own |

Find each address with `ipconfig` (IPv4 Address of the Wi-Fi adapter). Both laptops must be on the same Wi-Fi or the same phone hotspot, and Windows should call that network **Private**.

## 0. What Laptop 2 needs

* PostgreSQL **16** installed (same major version as Laptop 1). Any postgres password works, because Laptop 2's data will be replaced by a copy of Laptop 1's.
* Node.js is only needed on the laptop that runs the website.
* Open **PowerShell as administrator** on both laptops for the steps below (Start, type PowerShell, right-click, Run as administrator).

## 1. Firewall (both laptops)

```
New-NetFirewallRule -DisplayName "PostgreSQL 5432" -Direction Inbound -Protocol TCP -LocalPort 5432 -Action Allow
```

Test from Laptop 2: `Test-NetConnection LAPTOP1_IP -Port 5432`. It must say `TcpTestSucceeded : True` once Laptop 1 is configured in step 2.

## 2. Laptop 1 (primary): settings and replication user

Settings added at the end of `postgresql.conf` override earlier ones:

```
$d = "C:\Program Files\PostgreSQL\16\data"
Add-Content "$d\postgresql.conf" "`nlisten_addresses = '*'`nwal_level = replica`nmax_wal_senders = 10`nwal_keep_size = 1024MB"
Add-Content "$d\pg_hba.conf" "`nhost replication replicator LAPTOP2_IP/32 scram-sha-256"
Add-Content "$d\pg_hba.conf" "host expiryguard eg_app LAPTOP1_IP/32 scram-sha-256"
Restart-Service postgresql-x64-16
```

The last `pg_hba.conf` line lets the website on Laptop 1 log in as `eg_app` on Laptop 2 after the switch. It is copied to Laptop 2 in step 3.

Create the replication user (SQL Shell or `psql` as postgres):

```
CREATE ROLE replicator WITH REPLICATION LOGIN PASSWORD 'repl123';
```

## 3. Laptop 2 (standby): copy Laptop 1

Do this **after** Laptop 1 has all its data (1,000,000 rows), because the copy is a full snapshot. On a slow laptop or hotspot it can take several minutes.

```
Stop-Service postgresql-x64-16
Rename-Item "C:\Program Files\PostgreSQL\16\data" "data_old"
$env:PGPASSWORD = "repl123"
& "C:\Program Files\PostgreSQL\16\bin\pg_basebackup.exe" -h LAPTOP1_IP -p 5432 -U replicator -D "C:\Program Files\PostgreSQL\16\data" -X stream -R -P
```

`-X stream` copies the changes made during the backup, and `-R` creates `standby.signal`, which makes this server start as a standby. If the service later fails to start with a permission error, give the service account access to the new folder, then start it:

```
icacls "C:\Program Files\PostgreSQL\16\data" /grant "NT AUTHORITY\NetworkService:(OI)(CI)F" /T
Start-Service postgresql-x64-16
```

## 4. Check that replication works

On **Laptop 1**, in psql connected to any database:

```
SELECT client_addr, state, sent_lsn, replay_lsn FROM pg_stat_replication;
```

You should see one row with `state = streaming`. On **Laptop 2**:

```
SELECT pg_is_in_recovery();
SHOW transaction_read_only;
SELECT count(*) FROM stock_batches;
```

Expected: `t`, `on`, and the same row count as Laptop 1 (about 1,000,000). Laptop 2 is read-only, so an `INSERT` there fails with "cannot execute INSERT in a read-only transaction".

## 5. The demo (what the professor asked for)

**Step 1. Show the sync.** In the website (running on Laptop 1), add a product such as `Test Biscuit 100 g`. On Laptop 2 run this and show that the product is there:

```
SELECT product_name FROM products ORDER BY product_id DESC LIMIT 1;
```

**Step 2. Show Laptop 2 before promotion.** Run the two checks. You should get `t` and `on`:

```
SELECT pg_is_in_recovery();
SHOW transaction_read_only;
```

**Step 3. Wait a few seconds** after your last change. On Laptop 1 check that `sent_lsn` equals `replay_lsn` in `pg_stat_replication`. Replication is asynchronous, so a change made a split second before the stop may not have arrived.

**Step 4. Disconnect Laptop 1.** Open Services, find `postgresql-x64-16`, right-click, and choose **Stop**.

**Step 5. Promote Laptop 2.** The professor's statements, in order:

```
SELECT pg_promote(true, 60);
SELECT pg_is_in_recovery();
SHOW transaction_read_only;
```

Expected: `t` for the promotion, then `f` and `off`.

**Step 6. Prove it is now the database.** Insert a row on Laptop 2, and show that the earlier changes from Laptop 1 are all there.

**Step 7. Show the website using it.** In the website's `.env`, list both laptops with Laptop 1 first, then restart `npm start`:

```
DB_HOSTS=LAPTOP1_IP:5432,LAPTOP2_IP:5432
```

The server checks each host with `pg_is_in_recovery()` and uses the one that accepts writes. Set `DB_HOSTS` before the demo, and test it once with both laptops running.

## 6. After the demo

Do **not** start Laptop 1 again as a normal server. Two writable copies would drift apart (split-brain). Rebuild Laptop 1 as a standby of Laptop 2 using the same steps as step 3 with the roles swapped, as in the lab's step 13.

## 7. What to say if asked

* **Streaming replication:** the standby receives the primary's write-ahead log continuously and replays it, so it stays a live copy.
* **Asynchronous:** the primary does not wait for the standby, so a crash can lose the very last commits. Synchronous replication avoids this but makes every commit wait.
* **Promotion:** `pg_promote()` ends recovery and makes the standby writable. Here it is manual. Tools such as Patroni or repmgr can do it automatically.
* **Split-brain:** if the old primary comes back writable, there are two different databases. Fence it, then rebuild it as a standby.
* **Not a backup:** a delete or corruption is replicated too.

## Troubleshooting

* **`pg_basebackup` says connection refused or times out:** check the firewall, that Laptop 1's `listen_addresses` took effect after the restart, and that both laptops are on the same network.
* **"no pg_hba.conf entry for replication connection":** the `LAPTOP2_IP/32` line is wrong or Laptop 1 was not restarted.
* **Service will not start on Laptop 2:** open `C:\Program Files\PostgreSQL\16\data\log` and read the newest file. Permission errors need the `icacls` line above.
* **The website cannot connect to Laptop 2 after promotion:** the `eg_app` line in `pg_hba.conf` has the wrong IP.
* Lab passwords are for class only. Use throwaway passwords.
