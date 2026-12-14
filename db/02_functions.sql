-- 02_functions.sql  (run as eg_admin)  -- Rubric 3: stored functions for retrieval, searching, filtering, calculating, reports.
-- All functions are SECURITY DEFINER: the web roles can run them but cannot read the tables directly.
-- Every list function returns total_count so the web page can show page numbers.
-- The functions with optional filters are PL/pgSQL so PostgreSQL plans each call with the real filter values
-- (a NULL filter disappears from the plan and the right index is used).

DO $$ BEGIN
  EXECUTE format('ALTER DATABASE %I SET plan_cache_mode = force_custom_plan', current_database());  -- keeps "optional filter" queries on their indexes
END $$;

-- Id of the signed-in user. The server sets it for each request; triggers and audit use it.
CREATE FUNCTION fn_current_user_id() RETURNS int LANGUAGE sql STABLE AS $$
  SELECT NULLIF(current_setting('app.user_id', true), '')::int
$$;

-- Login check. The password is compared with its bcrypt hash inside the database.
CREATE FUNCTION fn_login(p_username varchar, p_password text)
RETURNS TABLE (user_id int, username varchar, full_name varchar, role user_role)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT u.user_id, u.username, u.full_name, u.role
  FROM users u
  WHERE u.username = p_username AND u.status = 'Active' AND u.password_hash = crypt(p_password, u.password_hash)
$$;

-- Categories with how many products each has (owner page and filter drop-downs).
CREATE FUNCTION fn_list_categories()
RETURNS TABLE (category_id int, category_name varchar, moderate_days int, high_days int, products bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT c.category_id, c.category_name, c.moderate_days, c.high_days, count(p.product_id)
  FROM categories c LEFT JOIN products p USING (category_id)
  GROUP BY c.category_id ORDER BY c.category_name
$$;

-- Products with optional name search (trigram index) and category filter; paged.
CREATE FUNCTION fn_list_products(p_q text DEFAULT NULL, p_category_id int DEFAULT NULL, p_limit int DEFAULT 20, p_offset int DEFAULT 0)
RETURNS TABLE (product_id int, product_name varchar, unit varchar, is_active boolean, category_id int, category_name varchar, batches_in_stock bigint, total_count bigint)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
#variable_conflict use_column
BEGIN
  RETURN QUERY
  SELECT p.product_id, p.product_name, p.unit, p.is_active, c.category_id, c.category_name,
         (SELECT count(*) FROM stock_batches b WHERE b.product_id = p.product_id AND b.status = 'In stock'),
         count(*) OVER ()
  FROM products p JOIN categories c USING (category_id)
  WHERE (p_q IS NULL OR p.product_name ILIKE '%' || p_q || '%')
    AND (p_category_id IS NULL OR p.category_id = p_category_id)
  ORDER BY p.product_name LIMIT p_limit OFFSET p_offset;
END $$;

-- Batch history and search (any status). The table has 1,000,000+ rows, so the exact total is only counted up to 10,000
-- (total_count = 10001 means "more than 10,000"). This keeps the screen fast even with no filter at all.
CREATE FUNCTION fn_list_batches(p_q text DEFAULT NULL, p_risk risk_level DEFAULT NULL, p_category_id int DEFAULT NULL, p_status batch_status DEFAULT NULL, p_limit int DEFAULT 20, p_offset int DEFAULT 0)
RETURNS TABLE (batch_id bigint, product_id int, product_name varchar, category_name varchar, quantity int, date_received date, expiry_date date, status batch_status, days_left int, risk_level risk_level, total_count bigint)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
#variable_conflict use_column
BEGIN
  RETURN QUERY
  WITH f AS (
    SELECT v.* FROM v_batch v
    WHERE (p_q IS NULL OR v.product_name ILIKE '%' || p_q || '%')
      AND (p_risk IS NULL OR v.risk_level = p_risk)
      AND (p_category_id IS NULL OR v.category_id = p_category_id)
      AND (p_status IS NULL OR v.status = p_status)
    ORDER BY v.batch_id DESC LIMIT 10001
  )
  SELECT f.batch_id, f.product_id, f.product_name, f.category_name, f.quantity, f.date_received, f.expiry_date, f.status, f.days_left, f.risk_level,
         (SELECT count(*) FROM f)
  FROM f ORDER BY f.batch_id DESC LIMIT p_limit OFFSET p_offset;
END $$;

-- FEFO list: batches still in stock, nearest expiry date first.
CREATE FUNCTION fn_fefo_list(p_category_id int DEFAULT NULL, p_risk risk_level DEFAULT NULL, p_limit int DEFAULT 20, p_offset int DEFAULT 0)
RETURNS TABLE (batch_id bigint, product_name varchar, category_name varchar, quantity int, expiry_date date, days_left int, risk_level risk_level, total_count bigint)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
#variable_conflict use_column
BEGIN
  RETURN QUERY
  SELECT v.batch_id, v.product_name, v.category_name, v.quantity, v.expiry_date, v.days_left, v.risk_level, count(*) OVER ()
  FROM v_batch v
  WHERE v.status = 'In stock'
    AND (p_category_id IS NULL OR v.category_id = p_category_id)
    AND (p_risk IS NULL OR v.risk_level = p_risk)
  ORDER BY v.expiry_date, v.batch_id LIMIT p_limit OFFSET p_offset;
END $$;

-- The five counters on the dashboard, in one row.
CREATE FUNCTION fn_dashboard()
RETURNS TABLE (products bigint, in_stock bigint, expired bigint, high bigint, moderate bigint, low bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT (SELECT count(*) FROM products WHERE is_active),
         count(*), count(*) FILTER (WHERE risk_level = 'Expired'), count(*) FILTER (WHERE risk_level = 'High'),
         count(*) FILTER (WHERE risk_level = 'Moderate'), count(*) FILTER (WHERE risk_level = 'Low')
  FROM v_batch WHERE status = 'In stock'
$$;

-- Alerts that are still open (or acknowledged ones), newest first; paged.
CREATE FUNCTION fn_list_alerts(p_acknowledged boolean DEFAULT false, p_limit int DEFAULT 20, p_offset int DEFAULT 0)
RETURNS TABLE (alert_id bigint, batch_id bigint, product_name varchar, quantity int, expiry_date date, days_left int, risk_level risk_level, created_at timestamptz, total_count bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT a.alert_id, a.batch_id, v.product_name, v.quantity, v.expiry_date, v.days_left, a.risk_level, a.created_at, count(*) OVER ()
  FROM alerts a JOIN v_batch v USING (batch_id)
  WHERE a.is_acknowledged = p_acknowledged
  ORDER BY v.expiry_date, a.alert_id LIMIT p_limit OFFSET p_offset
$$;

-- All users without their password hashes.
CREATE FUNCTION fn_list_users()
RETURNS TABLE (user_id int, username varchar, full_name varchar, role user_role, status varchar)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT user_id, username, full_name, role, status FROM users ORDER BY username
$$;

-- Actions staff recorded (discard, mark down, ...), newest first; paged.
CREATE FUNCTION fn_list_activity(p_limit int DEFAULT 20, p_offset int DEFAULT 0)
RETURNS TABLE (log_id bigint, action_date timestamptz, product_name varchar, action_type action_kind, quantity int, reason varchar, username varchar, total_count bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT l.log_id, l.action_date, p.product_name, l.action_type, l.quantity, l.reason, u.username, count(*) OVER ()
  FROM activity_logs l JOIN stock_batches b USING (batch_id) JOIN products p USING (product_id) LEFT JOIN users u USING (user_id)
  ORDER BY l.log_id DESC LIMIT p_limit OFFSET p_offset
$$;

-- The audit trail written by the triggers, newest first; paged.
CREATE FUNCTION fn_list_audit(p_limit int DEFAULT 20, p_offset int DEFAULT 0)
RETURNS TABLE (audit_id bigint, changed_at timestamptz, table_name text, operation text, record_id text, username varchar, total_count bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT a.audit_id, a.changed_at, a.table_name, a.operation, a.record_id, u.username, count(*) OVER ()
  FROM audit_log a LEFT JOIN users u ON u.user_id = a.changed_by
  ORDER BY a.audit_id DESC LIMIT p_limit OFFSET p_offset
$$;

-- Report 1: batches that expire between two dates.
CREATE FUNCTION fn_report_expiring(p_from date DEFAULT current_date, p_to date DEFAULT current_date + 30, p_category_id int DEFAULT NULL, p_limit int DEFAULT 20, p_offset int DEFAULT 0)
RETURNS TABLE (batch_id bigint, product_name varchar, category_name varchar, quantity int, expiry_date date, days_left int, risk_level risk_level, total_count bigint)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
#variable_conflict use_column
BEGIN
  RETURN QUERY
  SELECT v.batch_id, v.product_name, v.category_name, v.quantity, v.expiry_date, v.days_left, v.risk_level, count(*) OVER ()
  FROM v_batch v
  WHERE v.status = 'In stock' AND v.expiry_date BETWEEN p_from AND p_to
    AND (p_category_id IS NULL OR v.category_id = p_category_id)
  ORDER BY v.expiry_date, v.batch_id LIMIT p_limit OFFSET p_offset;
END $$;

-- Report 2: what was done with batches between two dates, summed by action type.
CREATE FUNCTION fn_report_actions(p_from date DEFAULT current_date - 30, p_to date DEFAULT current_date)
RETURNS TABLE (action_type action_kind, actions bigint, units bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT action_type, count(*), sum(quantity)::bigint
  FROM activity_logs WHERE action_date >= p_from AND action_date < p_to + 1
  GROUP BY action_type ORDER BY action_type
$$;
