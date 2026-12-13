-- test_demo.sql: shows roles, procedures, and triggers working. Every block is rolled back, so no data changes.
-- Run as the app login:  PGPASSWORD=app_change_me psql -h localhost -U eg_app -d expiryguard -f db/test_demo.sql
\set ON_ERROR_ROLLBACK on
\echo '=== 1. The login role alone cannot read tables or run owner routines (expect 2 errors)'
SELECT count(*) FROM products;
CALL sp_user_delete(1);

\echo '=== 2. Employee: routines work; direct table access and owner routines are refused (expect 2 errors)'
BEGIN; SET LOCAL ROLE eg_employee; SELECT set_config('app.user_id', '2', true) \gset
SELECT count(*) AS in_stock FROM fn_fefo_list(NULL, NULL, 1, 0);
SELECT count(*) FROM stock_batches;
CALL sp_category_create('Test', 10, 3, NULL);
ROLLBACK;

\echo '=== 3. Triggers: a batch that expires in 2 days gets an alert; a bad date is refused (expect 1 error)'
BEGIN; SET LOCAL ROLE eg_employee; SELECT set_config('app.user_id', '2', true) \gset
CALL sp_batch_create(1, 10, current_date, current_date + 2, NULL) \gset
SELECT batch_id, status, risk_level, days_left FROM fn_list_batches(NULL, NULL, NULL, NULL, 1, 0);
SELECT alert_id, risk_level FROM fn_list_alerts(false, 100000, 0) WHERE batch_id = :p_id;
CALL sp_batch_create(1, 10, current_date, current_date - 1, NULL);
ROLLBACK;

\echo '=== 4. Record action: the trigger lowers the quantity and sets the status (expect 2 errors)'
BEGIN; SET LOCAL ROLE eg_employee; SELECT set_config('app.user_id', '2', true) \gset
CALL sp_batch_create(1, 10, current_date, current_date + 20, NULL) \gset
CALL sp_record_action(:p_id, 'Discarded', 4, 'Packaging damaged', NULL);
SELECT batch_id, quantity, status FROM fn_list_batches(NULL, NULL, NULL, NULL, 1, 0);
CALL sp_record_action(:p_id, 'Discarded', 99, 'Too many', NULL);
CALL sp_record_action(:p_id, 'Discarded', 6, '', NULL);
CALL sp_record_action(:p_id, 'Discarded', 6, 'Rest of the batch', NULL);
SELECT batch_id, quantity, status FROM fn_list_batches(NULL, NULL, NULL, NULL, 1, 0);
ROLLBACK;

\echo '=== 5. Owner: management routines work and the audit trigger records them (expect 2 errors)'
BEGIN; SET LOCAL ROLE eg_owner; SELECT set_config('app.user_id', '1', true) \gset
CALL sp_category_create('Test category', 10, 3, NULL);
CALL sp_category_create('Test category', 10, 3, NULL);
CALL sp_category_create('Bad thresholds', 3, 10, NULL);
SELECT table_name, operation, record_id, username FROM fn_list_audit(2, 0);
ROLLBACK;
