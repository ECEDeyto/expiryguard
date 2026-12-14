# ExpiryGuard: Database Administration

This file maps the Database Administration rubric to the files in this repository. It is for the Database Administration subject only.

| Rubric item | Where |
|---|---|
| `generate_series()`, 1,000,000+ rows (10 pts) | `db/07_seed_generate_series.sql` fills `stock_batches` (1,000,000 rows) and 150,000+ `activity_logs`; relationships are valid (foreign keys), dates and statuses are realistic |
| Indexes (15 pts) | `db/05_indexes.sql` (partial, B-tree, BRIN, GIN trigram) and `db/benchmark.sql` (before and after timings) |
| Functions (15 pts) | `db/02_functions.sql`: `fn_login`, `fn_list_*`, `fn_fefo_list`, `fn_dashboard`, `fn_report_expiring`, `fn_report_actions`, `fn_risk_level` |
| Stored procedures for CUD (15 pts) | `db/03_procedures.sql`: `sp_*_create / update / delete`, `sp_record_action`, `sp_alert_acknowledge`, `sp_refresh_alerts`, `sp_change_password` (also in `db/08_change_password.sql`); validation, `EXCEPTION` handling, one transaction per call |
| Roles, GRANT, REVOKE (15 pts) | `db/00_roles.sql` and `db/06_security.sql`; the web roles cannot read any table, they can only run the routines they are granted |
| Triggers (15 pts) | `db/04_triggers.sql`: audit log, validation, automatic status, automatic alerts, inventory adjustment |
| High availability (15 pts) | `ha/` streaming replication, monitoring, failover, and automatic reconnection (`server/db.js`); see `ha/README.md` |

To see the roles, procedures, and triggers work: `PGPASSWORD=app_change_me psql -h localhost -U eg_app -d expiryguard -f db/test_demo.sql` (everything is rolled back).

