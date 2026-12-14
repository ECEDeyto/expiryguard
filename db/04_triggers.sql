-- 04_triggers.sql  (run as eg_admin)  -- Rubric 6: triggers.
-- fn_raise_alert is placed here because both the trigger and sp_refresh_alerts use it.

-- Creates an alert unless the batch already has an open alert at this risk level.
-- Older open alerts of the same batch are closed, so each batch shows only its latest alert.
CREATE FUNCTION fn_raise_alert(p_batch bigint, p_risk risk_level) RETURNS void
LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM alerts WHERE batch_id = p_batch AND risk_level = p_risk AND NOT is_acknowledged) THEN
    UPDATE alerts SET is_acknowledged = true WHERE batch_id = p_batch AND NOT is_acknowledged;
    INSERT INTO alerts (batch_id, risk_level) VALUES (p_batch, p_risk);
  END IF;
END $$;

-- 1. Audit logging: one function reused on four tables (the table's key column is passed as the trigger argument).
CREATE FUNCTION trg_audit() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_new jsonb := CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) - 'password_hash' END;
        v_old jsonb := CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) - 'password_hash' END;
BEGIN
  INSERT INTO audit_log (table_name, operation, record_id, changed_by, old_data, new_data)
  VALUES (TG_TABLE_NAME, TG_OP, coalesce(v_new, v_old) ->> TG_ARGV[0], fn_current_user_id(), v_old, v_new);
  RETURN NULL;
END $$;

-- Audit triggers: log every insert, update and delete on the four main tables.
CREATE TRIGGER audit_users      AFTER INSERT OR UPDATE OR DELETE ON users         FOR EACH ROW EXECUTE FUNCTION trg_audit('user_id');
CREATE TRIGGER audit_categories AFTER INSERT OR UPDATE OR DELETE ON categories    FOR EACH ROW EXECUTE FUNCTION trg_audit('category_id');
CREATE TRIGGER audit_products   AFTER INSERT OR UPDATE OR DELETE ON products      FOR EACH ROW EXECUTE FUNCTION trg_audit('product_id');
CREATE TRIGGER audit_batches    AFTER INSERT OR UPDATE OR DELETE ON stock_batches FOR EACH ROW EXECUTE FUNCTION trg_audit('batch_id');

-- 2. Data validation and automatic status: a batch with 0 units is "Sold out"; a batch that has units cannot be "Sold out".
CREATE FUNCTION trg_batch_check() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.expiry_date < NEW.date_received THEN RAISE EXCEPTION 'The expiry date cannot be earlier than the date received.'; END IF;
  IF NEW.quantity = 0 AND NEW.status = 'In stock' THEN NEW.status := 'Sold out'; END IF;
  IF NEW.quantity > 0 AND NEW.status = 'Sold out' THEN NEW.status := 'In stock'; END IF;
  RETURN NEW;
END $$;
-- Refuse a batch whose expiry date is before its received date; keep the status in step with the quantity (0 = Sold out).
CREATE TRIGGER batch_check BEFORE INSERT OR UPDATE ON stock_batches FOR EACH ROW EXECUTE FUNCTION trg_batch_check();

-- 3. Automatic alerts: when a batch is saved, raise an alert if it is at risk; close its alerts when it leaves stock.
CREATE FUNCTION trg_batch_alert() RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
DECLARE v_risk risk_level;
BEGIN
  IF NEW.status <> 'In stock' THEN
    UPDATE alerts SET is_acknowledged = true WHERE batch_id = NEW.batch_id AND NOT is_acknowledged;
  ELSE
    SELECT fn_risk_level(NEW.expiry_date, c.moderate_days, c.high_days) INTO v_risk
    FROM products p JOIN categories c USING (category_id) WHERE p.product_id = NEW.product_id;
    IF v_risk <> 'Low' THEN PERFORM fn_raise_alert(NEW.batch_id, v_risk); END IF;
  END IF;
  RETURN NULL;
END $$;
-- Create an alert when a batch becomes Moderate, High or Expired.
CREATE TRIGGER batch_alert AFTER INSERT OR UPDATE OF expiry_date, status, product_id ON stock_batches FOR EACH ROW EXECUTE FUNCTION trg_batch_alert();

-- 4. Inventory adjustment: recording an action lowers the batch quantity and sets its status.
CREATE FUNCTION trg_activity_adjust() RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF NEW.action_type <> 'Marked down' THEN
    UPDATE stock_batches SET quantity = quantity - NEW.quantity,
           status = CASE WHEN quantity - NEW.quantity > 0 THEN status
                         WHEN NEW.action_type = 'Sold out' THEN 'Sold out'::batch_status
                         ELSE 'Removed'::batch_status END
    WHERE batch_id = NEW.batch_id;
  END IF;
  RETURN NULL;
END $$;
-- Reduce the batch quantity (and mark it Removed/Sold out) when an action is recorded.
CREATE TRIGGER activity_adjust AFTER INSERT ON activity_logs FOR EACH ROW EXECUTE FUNCTION trg_activity_adjust();
