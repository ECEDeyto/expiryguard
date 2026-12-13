-- 00_roles.sql  (run as the postgres superuser)
-- Creates the cluster-level roles. The rest of the database objects are created by eg_admin.
--   eg_admin    owns every table, function, and procedure (used only for setup)
--   eg_app      the login the web server uses; it has no table or routine rights of its own
--   eg_employee daily work: products, batches, alerts, FEFO list, actions
--   eg_owner    everything an employee can do, plus categories, users, reports, logs
-- Change these passwords before using the system for real.
DO $$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'eg_admin')    THEN CREATE ROLE eg_admin LOGIN PASSWORD 'admin_change_me' CREATEDB; END IF;
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'eg_app')      THEN CREATE ROLE eg_app LOGIN NOINHERIT PASSWORD 'app_change_me'; END IF;
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'eg_employee') THEN CREATE ROLE eg_employee NOLOGIN; END IF;
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'eg_owner')    THEN CREATE ROLE eg_owner NOLOGIN; END IF;
END $$;
GRANT eg_employee TO eg_owner;             -- an owner can do everything an employee can
GRANT eg_owner, eg_employee TO eg_app;     -- the app switches to one of them per request (SET ROLE)
