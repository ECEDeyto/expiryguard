-- 01_schema.sql  (run as eg_admin inside the expiryguard database)
CREATE EXTENSION IF NOT EXISTS pgcrypto;   -- password hashing
CREATE EXTENSION IF NOT EXISTS pg_trgm;    -- fast "contains" search on product names

CREATE TYPE user_role    AS ENUM ('Owner', 'Employee');
CREATE TYPE batch_status AS ENUM ('In stock', 'Sold out', 'Removed');
CREATE TYPE action_kind  AS ENUM ('Marked down', 'Removed from shelf', 'Discarded', 'Sold out');
CREATE TYPE risk_level   AS ENUM ('Low', 'Moderate', 'High', 'Expired');

CREATE TABLE users (
  user_id       serial PRIMARY KEY,
  username      varchar(50) NOT NULL UNIQUE,
  full_name     varchar(100) NOT NULL,
  password_hash text NOT NULL,
  role          user_role NOT NULL,
  status        varchar(10) NOT NULL DEFAULT 'Active' CHECK (status IN ('Active', 'Inactive')),
  created_at    timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE categories (
  category_id   serial PRIMARY KEY,
  category_name varchar(60) NOT NULL UNIQUE,
  moderate_days int NOT NULL CHECK (moderate_days > 0),   -- Moderate risk at or below this many days left
  high_days     int NOT NULL CHECK (high_days >= 0),      -- High risk at or below this many days left
  CHECK (high_days < moderate_days)
);

CREATE TABLE products (
  product_id   serial PRIMARY KEY,
  category_id  int NOT NULL REFERENCES categories,
  product_name varchar(100) NOT NULL,
  unit         varchar(20) NOT NULL DEFAULT 'piece',
  is_active    boolean NOT NULL DEFAULT true,
  UNIQUE (category_id, product_name)
);

CREATE TABLE stock_batches (                -- the transactional table (1,000,000+ rows after seeding)
  batch_id      bigserial PRIMARY KEY,
  product_id    int NOT NULL REFERENCES products,
  quantity      int NOT NULL CHECK (quantity >= 0),
  date_received date NOT NULL,
  expiry_date   date NOT NULL,
  status        batch_status NOT NULL DEFAULT 'In stock',
  created_by    int REFERENCES users,
  CHECK (expiry_date >= date_received)
);

CREATE TABLE alerts (
  alert_id        bigserial PRIMARY KEY,
  batch_id        bigint NOT NULL REFERENCES stock_batches ON DELETE CASCADE,
  risk_level      risk_level NOT NULL CHECK (risk_level <> 'Low'),
  created_at      timestamptz NOT NULL DEFAULT now(),
  is_acknowledged boolean NOT NULL DEFAULT false,
  acknowledged_by int REFERENCES users
);

CREATE TABLE activity_logs (
  log_id      bigserial PRIMARY KEY,
  batch_id    bigint NOT NULL REFERENCES stock_batches,
  user_id     int REFERENCES users,
  action_type action_kind NOT NULL,
  quantity    int NOT NULL CHECK (quantity >= 0),
  reason      varchar(255),
  action_date timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE audit_log (                    -- filled by triggers
  audit_id   bigserial PRIMARY KEY,
  table_name text NOT NULL,
  operation  text NOT NULL,
  record_id  text,
  changed_by int,
  changed_at timestamptz NOT NULL DEFAULT now(),
  old_data   jsonb,
  new_data   jsonb
);

-- Risk rule used everywhere (functions, triggers, views): days left against the category thresholds.
CREATE FUNCTION fn_risk_level(p_expiry date, p_moderate int, p_high int) RETURNS risk_level
LANGUAGE sql STABLE AS $$
  SELECT (CASE WHEN p_expiry < current_date               THEN 'Expired'
               WHEN p_expiry - current_date <= p_high     THEN 'High'
               WHEN p_expiry - current_date <= p_moderate THEN 'Moderate'
               ELSE 'Low' END)::risk_level
$$;

-- One view that joins a batch with its product, category, days left, and risk level.
CREATE VIEW v_batch AS
SELECT b.batch_id, b.product_id, p.product_name, p.unit, c.category_id, c.category_name,
       b.quantity, b.date_received, b.expiry_date, b.status,
       b.expiry_date - current_date AS days_left,
       fn_risk_level(b.expiry_date, c.moderate_days, c.high_days) AS risk_level
FROM stock_batches b
JOIN products p USING (product_id)
JOIN categories c USING (category_id);
