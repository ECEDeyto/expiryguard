-- 05_indexes.sql  (run as eg_admin, after the seed)  -- Rubric 2: query optimization with indexes.
-- Which query each index serves:
--   FEFO list and dashboard (in-stock batches, nearest expiry first)   -> idx_batches_instock_expiry (partial index)
--   Batches of one product (product page, product list counts)         -> idx_batches_product, idx_batches_instock_product
--   Batch history filtered by date                                     -> idx_batches_received (BRIN: tiny, rows are loaded in date order)
--   "Contains" search on product name (ILIKE '%milk%')                 -> idx_products_name_trgm (GIN, trigram)
--   Open alerts                                                        -> idx_alerts_open
--   Activity log and audit log screens (newest first), reports by date -> idx_logs_*, idx_audit_changed
CREATE INDEX idx_batches_instock_expiry  ON stock_batches (expiry_date, batch_id) WHERE status = 'In stock';
CREATE INDEX idx_batches_instock_product ON stock_batches (product_id) WHERE status = 'In stock';
CREATE INDEX idx_batches_product         ON stock_batches (product_id);
CREATE INDEX idx_batches_received        ON stock_batches USING brin (date_received);
CREATE INDEX idx_products_name_trgm      ON products USING gin (product_name gin_trgm_ops);
CREATE INDEX idx_products_category       ON products (category_id);
CREATE INDEX idx_alerts_open             ON alerts (batch_id) WHERE NOT is_acknowledged;
CREATE INDEX idx_alerts_batch            ON alerts (batch_id);
CREATE INDEX idx_logs_batch              ON activity_logs (batch_id);
CREATE INDEX idx_logs_date               ON activity_logs (action_date);
CREATE INDEX idx_audit_changed           ON audit_log (changed_at);
ANALYZE users, categories, products, stock_batches, alerts, activity_logs, audit_log;
