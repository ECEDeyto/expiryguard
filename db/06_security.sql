-- 06_security.sql  (run as eg_admin)  -- Rubric 5: role-based access with CREATE ROLE (00_roles.sql), GRANT, and REVOKE.
-- Principle of least privilege:
--   * Nobody except eg_admin can touch a table directly. The web roles only EXECUTE functions and procedures.
--   * Employees get daily-work routines. Owners get those plus the management routines.
--   * The login role eg_app can only run fn_login and sp_refresh_alerts on its own; everything else needs SET ROLE.

REVOKE ALL ON ALL TABLES    IN SCHEMA public FROM PUBLIC, eg_app, eg_employee, eg_owner;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC, eg_app, eg_employee, eg_owner;
REVOKE EXECUTE ON ALL ROUTINES IN SCHEMA public FROM PUBLIC;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT CONNECT ON DATABASE expiryguard TO eg_app;
GRANT USAGE ON SCHEMA public TO eg_app, eg_employee, eg_owner;

-- Login role (no data access beyond these two).
GRANT EXECUTE ON FUNCTION  fn_login(varchar, text) TO eg_app;
GRANT EXECUTE ON PROCEDURE sp_refresh_alerts()     TO eg_app;

-- Employee: daily work.
GRANT EXECUTE ON FUNCTION
  fn_list_categories(), fn_list_products(text, int, int, int),
  fn_list_batches(text, risk_level, int, batch_status, int, int), fn_fefo_list(int, risk_level, int, int),
  fn_dashboard(), fn_list_alerts(boolean, int, int), fn_list_activity(int, int)
TO eg_employee;
GRANT EXECUTE ON PROCEDURE
  sp_product_create(int, varchar, varchar, boolean, int), sp_product_update(int, int, varchar, varchar, boolean), sp_product_delete(int),
  sp_batch_create(int, int, date, date, bigint), sp_batch_update(bigint, int, int, date, date), sp_batch_delete(bigint),
  sp_record_action(bigint, action_kind, int, varchar, bigint), sp_alert_acknowledge(bigint)
TO eg_employee;

-- Owner (also inherits everything the employee has): management and reports.
GRANT EXECUTE ON FUNCTION
  fn_list_users(), fn_list_audit(int, int),
  fn_report_expiring(date, date, int, int, int), fn_report_actions(date, date)
TO eg_owner;
GRANT EXECUTE ON PROCEDURE
  sp_category_create(varchar, int, int, int), sp_category_update(int, varchar, int, int), sp_category_delete(int),
  sp_user_create(varchar, varchar, text, user_role, int), sp_user_update(int, varchar, varchar, text, user_role, varchar), sp_user_delete(int)
TO eg_owner;
