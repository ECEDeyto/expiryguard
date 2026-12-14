-- 03_procedures.sql  (run as eg_admin)  -- Rubric 4: stored procedures for every INSERT, UPDATE, DELETE.
-- Each procedure validates its input, turns database errors into readable messages, and runs in one transaction
-- (the web server wraps every CALL in BEGIN/COMMIT, so a failed procedure changes nothing).

-- ---------- categories (owner only) ----------
CREATE PROCEDURE sp_category_create(p_name varchar, p_moderate int, p_high int, INOUT p_id int DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF btrim(coalesce(p_name, '')) = '' THEN RAISE EXCEPTION 'Category name is required.'; END IF;
  IF p_high IS NULL OR p_moderate IS NULL OR p_high < 0 OR p_high >= p_moderate THEN
    RAISE EXCEPTION 'High-risk days must be 0 or more and less than Moderate-risk days.';
  END IF;
  INSERT INTO categories (category_name, moderate_days, high_days) VALUES (btrim(p_name), p_moderate, p_high) RETURNING category_id INTO p_id;
EXCEPTION WHEN unique_violation THEN RAISE EXCEPTION 'Category "%" already exists.', p_name;
END $$;

-- Edit a category and its risk thresholds (High days must be less than Moderate days).
CREATE PROCEDURE sp_category_update(p_id int, p_name varchar, p_moderate int, p_high int)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF btrim(coalesce(p_name, '')) = '' THEN RAISE EXCEPTION 'Category name is required.'; END IF;
  IF p_high IS NULL OR p_moderate IS NULL OR p_high < 0 OR p_high >= p_moderate THEN
    RAISE EXCEPTION 'High-risk days must be 0 or more and less than Moderate-risk days.';
  END IF;
  UPDATE categories SET category_name = btrim(p_name), moderate_days = p_moderate, high_days = p_high WHERE category_id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Category % does not exist.', p_id; END IF;
EXCEPTION WHEN unique_violation THEN RAISE EXCEPTION 'Category "%" already exists.', p_name;
END $$;

-- Delete a category; refused while products still use it.
CREATE PROCEDURE sp_category_delete(p_id int)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  DELETE FROM categories WHERE category_id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Category % does not exist.', p_id; END IF;
EXCEPTION WHEN foreign_key_violation THEN RAISE EXCEPTION 'This category still has products. Move or delete them first.';
END $$;

-- ---------- products ----------
CREATE PROCEDURE sp_product_create(p_category_id int, p_name varchar, p_unit varchar, p_is_active boolean, INOUT p_id int DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF btrim(coalesce(p_name, '')) = '' THEN RAISE EXCEPTION 'Product name is required.'; END IF;
  INSERT INTO products (category_id, product_name, unit, is_active)
  VALUES (p_category_id, btrim(p_name), coalesce(nullif(btrim(p_unit), ''), 'piece'), coalesce(p_is_active, true)) RETURNING product_id INTO p_id;
EXCEPTION
  WHEN unique_violation THEN RAISE EXCEPTION 'Product "%" already exists in this category.', p_name;
  WHEN foreign_key_violation THEN RAISE EXCEPTION 'Choose a valid category.';
END $$;

-- Edit a product; the name must stay unique.
CREATE PROCEDURE sp_product_update(p_id int, p_category_id int, p_name varchar, p_unit varchar, p_is_active boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF btrim(coalesce(p_name, '')) = '' THEN RAISE EXCEPTION 'Product name is required.'; END IF;
  UPDATE products SET category_id = p_category_id, product_name = btrim(p_name),
         unit = coalesce(nullif(btrim(p_unit), ''), 'piece'), is_active = coalesce(p_is_active, true)
  WHERE product_id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Product % does not exist.', p_id; END IF;
EXCEPTION
  WHEN unique_violation THEN RAISE EXCEPTION 'Product "%" already exists in this category.', p_name;
  WHEN foreign_key_violation THEN RAISE EXCEPTION 'Choose a valid category.';
END $$;

-- Delete a product only if it has no stock batches (mark it inactive instead).
CREATE PROCEDURE sp_product_delete(p_id int)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  DELETE FROM products WHERE product_id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Product % does not exist.', p_id; END IF;
EXCEPTION WHEN foreign_key_violation THEN RAISE EXCEPTION 'This product has stock batches. Edit it and mark it inactive instead.';
END $$;

-- ---------- stock batches ----------
CREATE PROCEDURE sp_batch_create(p_product_id int, p_quantity int, p_date_received date, p_expiry_date date, INOUT p_id bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF p_quantity IS NULL OR p_quantity <= 0 THEN RAISE EXCEPTION 'Quantity must be more than 0.'; END IF;
  IF p_date_received IS NULL OR p_expiry_date IS NULL THEN RAISE EXCEPTION 'Date received and expiry date are required.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM products WHERE product_id = p_product_id AND is_active) THEN RAISE EXCEPTION 'Choose an active product.'; END IF;
  INSERT INTO stock_batches (product_id, quantity, date_received, expiry_date, created_by)
  VALUES (p_product_id, p_quantity, p_date_received, p_expiry_date, fn_current_user_id()) RETURNING batch_id INTO p_id;
END $$;

-- Edit a stock batch; the batch trigger re-checks the dates.
CREATE PROCEDURE sp_batch_update(p_id bigint, p_product_id int, p_quantity int, p_date_received date, p_expiry_date date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF p_quantity IS NULL OR p_quantity < 0 THEN RAISE EXCEPTION 'Quantity cannot be negative.'; END IF;
  IF p_date_received IS NULL OR p_expiry_date IS NULL THEN RAISE EXCEPTION 'Date received and expiry date are required.'; END IF;
  UPDATE stock_batches SET product_id = p_product_id, quantity = p_quantity, date_received = p_date_received, expiry_date = p_expiry_date WHERE batch_id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Batch % does not exist.', p_id; END IF;
EXCEPTION WHEN foreign_key_violation THEN RAISE EXCEPTION 'Choose a valid product.';
END $$;

-- Delete a stock batch.
CREATE PROCEDURE sp_batch_delete(p_id bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  DELETE FROM stock_batches WHERE batch_id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Batch % does not exist.', p_id; END IF;
EXCEPTION WHEN foreign_key_violation THEN RAISE EXCEPTION 'This batch has recorded actions and cannot be deleted.';
END $$;

-- Record what was done with a batch. The trigger trg_activity_adjust then reduces the batch quantity and status.
CREATE PROCEDURE sp_record_action(p_batch_id bigint, p_action action_kind, p_quantity int, p_reason varchar, INOUT p_id bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_qty int; v_status batch_status;
BEGIN
  SELECT quantity, status INTO v_qty, v_status FROM stock_batches WHERE batch_id = p_batch_id FOR UPDATE;   -- lock the batch row
  IF NOT FOUND THEN RAISE EXCEPTION 'Batch % does not exist.', p_batch_id; END IF;
  IF v_status <> 'In stock' THEN RAISE EXCEPTION 'This batch is no longer in stock.'; END IF;
  IF p_quantity IS NULL OR p_quantity <= 0 OR p_quantity > v_qty THEN RAISE EXCEPTION 'Quantity must be between 1 and % (what is left in the batch).', v_qty; END IF;
  IF p_action IN ('Removed from shelf', 'Discarded') AND btrim(coalesce(p_reason, '')) = '' THEN RAISE EXCEPTION 'A reason is required when a batch is removed or discarded.'; END IF;
  INSERT INTO activity_logs (batch_id, user_id, action_type, quantity, reason)
  VALUES (p_batch_id, fn_current_user_id(), p_action, p_quantity, nullif(btrim(p_reason), '')) RETURNING log_id INTO p_id;
END $$;

-- Mark an alert as seen by the signed-in user.
CREATE PROCEDURE sp_alert_acknowledge(p_id bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE alerts SET is_acknowledged = true, acknowledged_by = fn_current_user_id() WHERE alert_id = p_id AND NOT is_acknowledged;
  IF NOT FOUND THEN RAISE EXCEPTION 'Alert % does not exist or was already acknowledged.', p_id; END IF;
END $$;

-- Automation: creates alerts for batches whose risk changed because time passed.
-- The web server runs it at start-up and every hour. It can also be scheduled with pg_cron.
CREATE PROCEDURE sp_refresh_alerts()
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE r record;
BEGIN
  FOR r IN SELECT v.batch_id, v.risk_level FROM v_batch v WHERE v.status = 'In stock' AND v.risk_level <> 'Low' LOOP
    PERFORM fn_raise_alert(r.batch_id, r.risk_level);
  END LOOP;
END $$;

-- ---------- users (owner only) ----------
CREATE PROCEDURE sp_user_create(p_username varchar, p_full_name varchar, p_password text, p_role user_role, INOUT p_id int DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF btrim(coalesce(p_username, '')) = '' OR btrim(coalesce(p_full_name, '')) = '' THEN RAISE EXCEPTION 'Username and full name are required.'; END IF;
  IF length(coalesce(p_password, '')) < 8 THEN RAISE EXCEPTION 'Password must be at least 8 characters.'; END IF;
  INSERT INTO users (username, full_name, password_hash, role) VALUES (btrim(p_username), btrim(p_full_name), crypt(p_password, gen_salt('bf')), p_role) RETURNING user_id INTO p_id;
EXCEPTION WHEN unique_violation THEN RAISE EXCEPTION 'Username "%" is already taken.', p_username;
END $$;

-- An empty password keeps the old one.
CREATE PROCEDURE sp_user_update(p_id int, p_username varchar, p_full_name varchar, p_password text, p_role user_role, p_status varchar)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF btrim(coalesce(p_username, '')) = '' OR btrim(coalesce(p_full_name, '')) = '' THEN RAISE EXCEPTION 'Username and full name are required.'; END IF;
  IF nullif(p_password, '') IS NOT NULL AND length(p_password) < 8 THEN RAISE EXCEPTION 'Password must be at least 8 characters.'; END IF;
  IF p_id = fn_current_user_id() AND (p_status <> 'Active' OR p_role <> 'Owner') THEN RAISE EXCEPTION 'You cannot deactivate or demote your own account.'; END IF;
  UPDATE users SET username = btrim(p_username), full_name = btrim(p_full_name), role = p_role, status = p_status,
         password_hash = CASE WHEN nullif(p_password, '') IS NULL THEN password_hash ELSE crypt(p_password, gen_salt('bf')) END
  WHERE user_id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'User % does not exist.', p_id; END IF;
EXCEPTION WHEN unique_violation THEN RAISE EXCEPTION 'Username "%" is already taken.', p_username;
END $$;

-- Delete a user; you cannot delete yourself, and a user with recorded work should be set Inactive instead.
CREATE PROCEDURE sp_user_delete(p_id int)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF p_id = fn_current_user_id() THEN RAISE EXCEPTION 'You cannot delete your own account.'; END IF;
  DELETE FROM users WHERE user_id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'User % does not exist.', p_id; END IF;
EXCEPTION WHEN foreign_key_violation THEN RAISE EXCEPTION 'This user has recorded work. Set the account to Inactive instead.';
END $$;
