# ExpiryGuard

A web-based expiry risk scoring and alert system for a local convenience store (Group 9, BSIT 3-2, PUP Sto. Tomas Campus).
Employees record products and stock batches with their expiry dates. The database works out the days left and a risk level
(Low, Moderate, High, Expired), raises alerts, and lists batches in FEFO (first-expired, first-out) order.

**Stack:** HTML, CSS, JavaScript, Bootstrap 5 (front end) · Node.js + Express (a thin server that only passes JSON to the database) · PostgreSQL (all rules and data changes).

> The data in this repository is **generated test data** (1,000,000 stock batches), not data from a real store.
> The category thresholds and shelf lives in `db/07_seed_generate_series.sql` are demo values. The store owner must set the real ones.

## Run it

You need PostgreSQL 15 or newer (16 tested), Node.js 18 or newer, and `bash` (Git Bash or WSL on Windows).

```bash
npm install
cp .env.example .env                       # then edit the passwords if you changed them
PGHOST=localhost PGUSER=postgres PGPASSWORD=<your postgres password> bash db/setup.sh   # builds the database and loads 1,000,000 rows (about a minute)
npm start                                  # http://localhost:3000
npm test                                   # optional: 8 automated checks of the API
```

Demo logins (change them in the Users page): `owner` / `ChangeMe123` and `employee` / `ChangeMe123`.
Without bash, run the files in `db/` by hand with `psql`, in this order: `00_roles.sql` (as postgres), `01` to `04` (as `eg_admin`, in a database named `expiryguard` owned by `eg_admin`), `07` (as postgres), then `05`, `06` and `08` (as `eg_admin`).

## How it works

```
Browser (public/)  --JSON-->  server/ (Express)  --CALL / SELECT-->  PostgreSQL
                                                  SET LOCAL ROLE eg_owner | eg_employee
```

* **Risk rule:** each category has two thresholds. Days left below 0 is *Expired*; at or below the High number is *High*; at or below the Moderate number is *Moderate*; otherwise *Low* (`fn_risk_level`).
* **Alerts:** a trigger raises an alert when a batch is saved at risk, and `sp_refresh_alerts()` (run by the server every hour) raises alerts for batches that became at risk as time passed.
* **Record action:** `sp_record_action` checks the quantity and reason, then a trigger lowers the batch quantity and sets its status (Sold out or Removed).
* **Permissions:** the server logs in as `eg_app`, which can do nothing by itself. For each request it switches to the user's role with `SET LOCAL ROLE`. PostgreSQL then allows or refuses the call, so the permission rules live only in `06_security.sql`.

## Documents

The system is one product. Each subject has its own document about it:

| Subject | Document |
|---|---|
| Programming (GitHub, responsive, CRUD, PostgreSQL, clean code) | `docs/programming.md` |
| Database Administration (rubric items) | `docs/database-administration.md` and `ha/README.md` |
| Systems Analysis and Design | the paper (PDF), which is submitted separately and is not part of this repository |

## Project layout

```
db/        SQL scripts, seed, benchmark, demo test      server/    Express server (db.js, resources.js, index.js)
ha/        replication and failover scripts              public/    index.html, app.js, style.css, vendor/ (Bootstrap)
```

## Push to GitHub

Create an empty repository on GitHub first, then:

```bash
git init -b main
git add .
git commit -m "ExpiryGuard: expiry risk scoring and alert system"
git remote add origin https://github.com/<your-username>/<your-repo>.git
git push -u origin main
```

`.env` and `node_modules/` are in `.gitignore` and will not be pushed.

## Notes

* Bootstrap 5.3 (MIT licence) is stored in `public/vendor/`, so the pages also work without Internet.
* Change every password (`00_roles.sql`, `.env`, the demo users) before using this for a real store.
* Sales, barcode scanning, automatic reordering, supplier and customer management, accounting, and multiple branches are outside the project scope.
