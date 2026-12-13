-- benchmark.sql: measures the same queries WITHOUT and WITH the indexes of 05_indexes.sql (Rubric 2).
-- Run as eg_admin:  PGPASSWORD=admin_change_me psql -h localhost -U eg_admin -d expiryguard -f db/benchmark.sql
-- The numbers depend on the computer. Compare the two runs, not the absolute values.
\set ON_ERROR_STOP on
\timing off
\pset format unaligned
\pset tuples_only on
CREATE TEMP TABLE bench (step text, query text, ms numeric);

CREATE PROCEDURE pg_temp.measure(p_step text, p_label text, p_sql text) LANGUAGE plpgsql AS $$
DECLARE t timestamptz; n int := 5; i int; best numeric := 1e12; d numeric;
BEGIN
  FOR i IN 1..n LOOP t := clock_timestamp(); EXECUTE p_sql; d := extract(epoch FROM clock_timestamp() - t) * 1000; best := least(best, d); END LOOP;
  INSERT INTO bench VALUES (p_step, p_label, round(best, 2));
END $$;

CREATE PROCEDURE pg_temp.run_all(p_step text) LANGUAGE plpgsql AS $$
BEGIN
  CALL pg_temp.measure(p_step, '1. FEFO list, first page (in stock, nearest expiry)',  'SELECT * FROM fn_fefo_list(NULL, NULL, 20, 0)');
  CALL pg_temp.measure(p_step, '2. Dashboard counts',                                  'SELECT * FROM fn_dashboard()');
  CALL pg_temp.measure(p_step, '3. Search product name containing "milk"',            'SELECT * FROM fn_list_products(''milk'', NULL, 20, 0)');
  CALL pg_temp.measure(p_step, '4. Batches of one product (search by its name)',       'SELECT * FROM fn_list_batches(''Fresh Milk 1 L'', NULL, NULL, ''In stock'', 20, 0)');
  CALL pg_temp.measure(p_step, '5. Newest batches, any status',                        'SELECT * FROM fn_list_batches(NULL, NULL, NULL, NULL, 20, 0)');
  CALL pg_temp.measure(p_step, '6. Report: batches expiring in the next 30 days',      'SELECT * FROM fn_report_expiring(current_date, current_date + 30, NULL, 20, 0)');
END $$;

-- Without indexes (only the primary keys remain).
DROP INDEX idx_batches_instock_expiry, idx_batches_instock_product, idx_batches_product, idx_batches_received,
           idx_products_name_trgm, idx_products_category, idx_alerts_open, idx_alerts_batch, idx_logs_batch, idx_logs_date, idx_audit_changed;
ANALYZE users, categories, products, stock_batches, alerts, activity_logs, audit_log;
CALL pg_temp.run_all('a_without');
\i db/05_indexes.sql
CALL pg_temp.run_all('b_with');

\pset format aligned
\pset tuples_only off
SELECT w.query AS "Query (best of 5 runs)", w.ms AS "Without indexes (ms)", i.ms AS "With indexes (ms)", round(w.ms / nullif(i.ms, 0), 1) AS "Faster by (x)"
FROM bench w JOIN bench i ON i.query = w.query AND i.step = 'b_with' WHERE w.step = 'a_without' ORDER BY w.query;
