-- 07_seed_generate_series.sql  (run as the postgres superuser, connected to expiryguard)
-- Rubric 1: generates 1,000,000 stock batches with generate_series(). Load it BEFORE the presentation.
-- This is generated TEST data. It is not real data from any store. The store is a made-up "Sample Store". Shelf lives and thresholds below are sample values.
-- Triggers are switched off during the load (session_replication_role = replica) so the load stays fast;
-- the alerts are created afterwards with sp_refresh_alerts().
\set ON_ERROR_STOP on
SET session_replication_role = replica;

INSERT INTO users (username, full_name, password_hash, role) VALUES
  ('owner',    'Sample Store Owner',    crypt('ChangeMe123', gen_salt('bf')), 'Owner'),
  ('employee', 'Sample Store Employee', crypt('ChangeMe123', gen_salt('bf')), 'Employee');

INSERT INTO categories (category_name, moderate_days, high_days) VALUES
  ('Beverages', 30, 14), ('Canned goods', 60, 30), ('Snacks', 30, 14), ('Dairy and eggs', 7, 3), ('Bread and bakery', 3, 1),
  ('Instant noodles and pasta', 30, 14), ('Condiments and sauces', 45, 21), ('Candy and sweets', 45, 21),
  ('Frozen food', 21, 10), ('Coffee, tea, and mixes', 45, 21);

INSERT INTO products (category_id, product_name, unit)
SELECT c.category_id, v.name, v.unit
FROM (VALUES
  ('Beverages','Bottled Water 500 mL','bottle'), ('Beverages','Bottled Water 1 L','bottle'), ('Beverages','Cola 1.5 L','bottle'), ('Beverages','Lemon-Lime Soda 500 mL','bottle'),
  ('Beverages','Orange Juice Drink 250 mL','pack'), ('Beverages','Iced Tea 500 mL','bottle'), ('Beverages','Sports Drink 500 mL','bottle'), ('Beverages','Energy Drink 250 mL','can'),
  ('Beverages','Chocolate Milk Drink 200 mL','pack'), ('Beverages','Mango Juice 1 L','pack'),
  ('Canned goods','Sardines in Tomato Sauce 155 g','can'), ('Canned goods','Corned Beef 150 g','can'), ('Canned goods','Luncheon Meat 340 g','can'), ('Canned goods','Tuna Flakes in Oil 180 g','can'),
  ('Canned goods','Sweet Corn Kernel 425 g','can'), ('Canned goods','Evaporated Milk 370 mL','can'), ('Canned goods','Condensed Milk 300 mL','can'), ('Canned goods','Meat Loaf 150 g','can'),
  ('Snacks','Potato Chips 60 g','pack'), ('Snacks','Corn Chips 55 g','pack'), ('Snacks','Cheese Curls 50 g','pack'), ('Snacks','Chocolate Wafer 38 g','pack'),
  ('Snacks','Crackers 10-pack','pack'), ('Snacks','Peanuts Roasted 100 g','pack'), ('Snacks','Biscuit Sandwich Cream','pack'), ('Snacks','Rice Crackers 100 g','pack'), ('Snacks','Popcorn Butter 80 g','pack'),
  ('Dairy and eggs','Fresh Milk 1 L','carton'), ('Dairy and eggs','Fresh Milk 250 mL','carton'), ('Dairy and eggs','Yogurt Drink 200 mL','bottle'), ('Dairy and eggs','Cheese Slices 12-pack','pack'),
  ('Dairy and eggs','Butter 200 g','pack'), ('Dairy and eggs','Eggs Tray of 12','tray'), ('Dairy and eggs','Cream Cheese 90 g','pack'),
  ('Bread and bakery','Loaf Bread Sliced','loaf'), ('Bread and bakery','Pandesal 10-pack','pack'), ('Bread and bakery','Ensaymada','piece'), ('Bread and bakery','Cheese Roll','piece'), ('Bread and bakery','Cake Slice Chocolate','piece'),
  ('Instant noodles and pasta','Instant Noodles Chicken','pack'), ('Instant noodles and pasta','Instant Noodles Beef','pack'), ('Instant noodles and pasta','Instant Noodles Cup Seafood','cup'),
  ('Instant noodles and pasta','Stir-Fry Noodles Original','pack'), ('Instant noodles and pasta','Spaghetti Pasta 500 g','pack'), ('Instant noodles and pasta','Macaroni Elbow 400 g','pack'), ('Instant noodles and pasta','Rice Vermicelli 227 g','pack'),
  ('Condiments and sauces','Soy Sauce 385 mL','bottle'), ('Condiments and sauces','Cane Vinegar 385 mL','bottle'), ('Condiments and sauces','Fish Sauce 350 mL','bottle'), ('Condiments and sauces','Tomato Ketchup 320 g','bottle'),
  ('Condiments and sauces','Mayonnaise 220 mL','jar'), ('Condiments and sauces','Chili Garlic Sauce 100 g','jar'), ('Condiments and sauces','Oyster Sauce 150 g','bottle'), ('Condiments and sauces','Cooking Oil 1 L','bottle'),
  ('Candy and sweets','Chewy Candy 100 g','pack'), ('Candy and sweets','Milk Chocolate Bar 30 g','bar'), ('Candy and sweets','Hard Candy Assorted 150 g','pack'), ('Candy and sweets','Marshmallow 100 g','pack'),
  ('Candy and sweets','Chewing Gum Mint','pack'), ('Candy and sweets','Jelly Cups 6-pack','pack'),
  ('Frozen food','Chicken Nuggets 200 g','pack'), ('Frozen food','Hotdog Regular 500 g','pack'), ('Frozen food','Longganisa 250 g','pack'), ('Frozen food','Ice Cream Cup Vanilla','cup'), ('Frozen food','Fish Fillet 400 g','pack'), ('Frozen food','Siomai 12-pack','pack'),
  ('Coffee, tea, and mixes','Instant Coffee 3-in-1 Stick','stick'), ('Coffee, tea, and mixes','Instant Coffee Jar 50 g','jar'), ('Coffee, tea, and mixes','Chocolate Drink Powder 200 g','pack'),
  ('Coffee, tea, and mixes','Tea Bags 25-pack','box'), ('Coffee, tea, and mixes','Powdered Juice Orange','sachet'), ('Coffee, tea, and mixes','Creamer 450 g','pack')
) AS v(cat, name, unit) JOIN categories c ON c.category_name = v.cat;

-- 1,000,000 batches over the last 2 years. Expiry = date received + the category's typical shelf life (+/- 30%).
WITH shelf(category_name, days) AS (VALUES
  ('Beverages',270), ('Canned goods',540), ('Snacks',150), ('Dairy and eggs',21), ('Bread and bakery',5),
  ('Instant noodles and pasta',180), ('Condiments and sauces',365), ('Candy and sweets',270), ('Frozen food',120), ('Coffee, tea, and mixes',365)),
raw AS (
  SELECT 1 + floor(random() * (SELECT max(product_id) FROM products))::int AS product_id,
         floor(random() * 730)::int AS age, random() AS r_exp, random() AS r_state, random() AS r_qty, 1 + floor(random() * 2)::int AS made_by
  FROM generate_series(1, 1000000)
),
calc AS (
  SELECT r.*, current_date - r.age AS received,
         current_date - r.age + greatest(1, round(s.days * (0.7 + 0.6 * r.r_exp))::int) AS expiry
  FROM raw r JOIN products p USING (product_id) JOIN categories c USING (category_id) JOIN shelf s USING (category_name)
)
INSERT INTO stock_batches (product_id, quantity, date_received, expiry_date, status, created_by)
SELECT product_id,
       CASE WHEN st = 'In stock' THEN 1 + floor(r_qty * 48)::int ELSE 0 END,
       received, expiry, st::batch_status, made_by
FROM (SELECT *, CASE WHEN expiry >= current_date THEN CASE WHEN r_state < CASE WHEN age <= 30 THEN 0.70 ELSE 0.05 END THEN 'In stock' ELSE 'Sold out' END
                     WHEN current_date - expiry <= 14 AND r_state < 0.15 THEN 'In stock'   -- expired recently and not yet removed
                     WHEN r_state < 0.35 THEN 'Removed' ELSE 'Sold out' END AS st
      FROM calc ORDER BY received, product_id) x;

-- Activity log entries for the removed batches (and a few sold-out ones).
INSERT INTO activity_logs (batch_id, user_id, action_type, quantity, reason, action_date)
SELECT b.batch_id, b.created_by,
       CASE WHEN b.status = 'Removed' THEN (ARRAY['Discarded','Removed from shelf'])[1 + floor(random() * 2)::int] ELSE 'Sold out' END::action_kind,
       1 + floor(random() * 24)::int,
       CASE WHEN b.status = 'Removed' THEN (ARRAY['Expired before it was sold','Packaging damaged','Past expiry date during shelf check'])[1 + floor(random() * 3)::int] END,
       b.expiry_date::timestamptz + (floor(random() * 3) || ' days')::interval
FROM stock_batches b
WHERE b.status = 'Removed' OR (b.status = 'Sold out' AND random() < 0.02);

SET session_replication_role = DEFAULT;
CALL sp_refresh_alerts();            -- creates the alerts for batches that are at risk today
ANALYZE;
SELECT (SELECT count(*) FROM stock_batches) AS batches, (SELECT count(*) FROM activity_logs) AS logs, (SELECT count(*) FROM alerts) AS alerts;
