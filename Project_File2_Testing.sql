-- File 2: functional testing. Run multivendor_ecommerce_final.sql first.
-- Statements marked ERROR are meant to fail.

USE multivendor_ecommerce;

-- PART A - BUSINESS QUERIES (joins, grouping, subqueries, CTE, window function, views)

-- T01 | Top 10 sellers by sales value (view vw_seller_sales)
SELECT seller_id, store_name, orders_count, units_sold, sales_value
FROM vw_seller_sales
ORDER BY sales_value DESC
LIMIT 10;

-- T02 | Order count and value by order status
SELECT order_status, COUNT(*) AS number_of_orders, SUM(order_total) AS total_order_value
FROM orders
GROUP BY order_status
ORDER BY total_order_value DESC;

-- T03 | Monthly revenue of paid orders (latest 12 months)
SELECT DATE_FORMAT(order_date, '%Y-%m') AS order_month,
       COUNT(*) AS order_count, SUM(order_total) AS revenue_value
FROM orders
WHERE order_status IN ('PAID','PROCESSING','SHIPPED','DELIVERED')
GROUP BY DATE_FORMAT(order_date, '%Y-%m')
ORDER BY order_month DESC
LIMIT 12;

-- T04 | Top 10 customers by spending (join + group)
SELECT u.user_id, u.full_name, COUNT(o.order_id) AS orders_placed, SUM(o.order_total) AS total_spent
FROM users AS u
INNER JOIN orders AS o ON o.user_id = u.user_id
WHERE o.order_status <> 'CANCELLED'
GROUP BY u.user_id, u.full_name
ORDER BY total_spent DESC
LIMIT 10;

-- T05 | Payment methods: successful payments and value
SELECT payment_method, COUNT(*) AS successful_payments, SUM(amount) AS total_amount
FROM payments
WHERE payment_status = 'SUCCESS'
GROUP BY payment_method
ORDER BY total_amount DESC;

-- T06 | Best-rated products (at least 2 reviews)
SELECT p.product_id, p.product_name, ROUND(AVG(r.rating), 2) AS average_rating, COUNT(*) AS review_count
FROM products AS p
INNER JOIN reviews AS r ON r.product_id = p.product_id
GROUP BY p.product_id, p.product_name
HAVING COUNT(*) >= 2
ORDER BY average_rating DESC, review_count DESC, p.product_id ASC
LIMIT 10;

-- T07 | Subquery: products that were never ordered (count)
SELECT COUNT(*) AS products_never_ordered
FROM products AS p
WHERE NOT EXISTS (SELECT 1 FROM order_items AS oi WHERE oi.product_id = p.product_id);

-- T08 | Subquery with ALL: products priced above every product in category 1
SELECT product_id, product_name, unit_price
FROM products
WHERE unit_price > ALL (SELECT unit_price FROM products WHERE category_id = 1)
ORDER BY unit_price DESC, product_id ASC
LIMIT 10;

-- T09 | CTE: average order value by shipping country
WITH order_country AS (
    SELECT order_id, order_total,
           SUBSTRING_INDEX(shipping_address, ', ', -1) AS country
    FROM orders
)
SELECT country, COUNT(*) AS order_count, ROUND(AVG(order_total), 2) AS average_order_value
FROM order_country
GROUP BY country
ORDER BY country;

-- T10 | Window function: top 2 products by revenue in each of the first 5 categories
WITH product_revenue AS (
    SELECT c.category_id, c.category_name, p.product_name,
           SUM(oi.line_total) AS revenue,
           RANK() OVER (PARTITION BY c.category_id ORDER BY SUM(oi.line_total) DESC) AS rank_in_category
    FROM order_items AS oi
    INNER JOIN products AS p   ON p.product_id = oi.product_id
    INNER JOIN categories AS c ON c.category_id = p.category_id
    GROUP BY c.category_id, c.category_name, p.product_id, p.product_name
)
SELECT category_name, product_name, revenue, rank_in_category
FROM product_revenue
WHERE rank_in_category <= 2 AND category_id <= 5
ORDER BY category_id, rank_in_category;

-- T11 | View: product catalogue with stock (top 10 by stock)
SELECT * FROM vw_product_catalogue
ORDER BY total_stock DESC, product_id ASC
LIMIT 10;

-- T12 | View: order and payment summary (first 10 orders)
SELECT * FROM vw_order_payment_summary
ORDER BY order_id
LIMIT 10;

-- T13 | Low stock: products at or below their reorder level (first 10)
SELECT p.product_name, w.warehouse_name, i.quantity_available, i.reorder_level
FROM inventory AS i
INNER JOIN products AS p   ON p.product_id = i.product_id
INNER JOIN warehouses AS w ON w.warehouse_id = i.warehouse_id
WHERE i.quantity_available <= i.reorder_level
ORDER BY i.quantity_available ASC, p.product_id ASC
LIMIT 10;

-- PART B - INTEGRITY RULES (E01 to E12; every test below must FAIL with the error shown; nothing is changed)

-- E01 | ERROR 1452 - foreign key: product for a seller that does not exist
INSERT INTO products (seller_id, category_id, product_name, sku, unit_price)
VALUES (999999, 1, 'Test product', 'SKU-TEST-1', 10.00);

-- E02 | ERROR 1062 - unique: user with an email that already exists
INSERT INTO users (full_name, email, password_hash)
VALUES ('Test User', 'user0001@example.com', SHA2('test', 256));

-- E03 | ERROR 3819 - CHECK: product with a negative price
INSERT INTO products (seller_id, category_id, product_name, sku, unit_price)
VALUES (1, 1, 'Test product', 'SKU-TEST-2', -5.00);

-- E04 | ERROR 1451 - RESTRICT: delete a product that has orders
DELETE FROM products
WHERE product_id = (SELECT MIN(product_id) FROM order_items);

-- E05 | ERROR 1644 - trigger: review from a customer who never bought the product
INSERT INTO reviews (user_id, product_id, rating, review_comment)
VALUES (1, 1, 5, 'Test review');

-- E06 | ERROR 1644 - trigger: order line for a product that is not ACTIVE
INSERT INTO order_items (order_id, product_id, product_name_snapshot, unit_price_snapshot, quantity, line_total)
SELECT 1, product_id, product_name, unit_price, 1, unit_price
FROM products
WHERE product_status <> 'ACTIVE'
LIMIT 1;

-- E07 | ERROR 1644 - trigger: payment amount different from the order total
INSERT INTO payments (order_id, payment_reference, payment_method, payment_status, amount)
VALUES (1, 'PAY-TEST-1', 'CARD', 'PENDING', 1.00);

-- E08 | ERROR 1062 - rule: a second ACTIVE cart for the same customer
INSERT INTO carts (user_id, cart_status)
SELECT user_id, 'ACTIVE' FROM carts WHERE cart_status = 'ACTIVE' LIMIT 1;

-- E09 | ERROR 3819 - CHECK: SUCCESS payment without a paid_at time
UPDATE payments
SET paid_at = NULL
WHERE payment_id = (SELECT MIN(payment_id) FROM (SELECT payment_id FROM payments WHERE payment_status = 'SUCCESS') AS x);

-- E10 | ERROR 3819 - CHECK: order line whose line_total is not quantity x price
UPDATE order_items
SET line_total = 1.00
WHERE order_item_id = 1;

-- E11 | ERROR 1644 - trigger: change a payment amount so that it differs from the order total
UPDATE payments
SET amount = amount + 1.00
WHERE payment_id = 1;

-- E12 | ERROR 1644 - trigger: add an order line to an order whose payment is already SUCCESS
INSERT INTO order_items (order_id, product_id, product_name_snapshot, unit_price_snapshot, quantity, line_total)
SELECT 1, product_id, product_name, unit_price, 1, unit_price
FROM products
WHERE product_status = 'ACTIVE'
  AND product_id NOT IN (SELECT product_id FROM order_items WHERE order_id = 1)
ORDER BY product_id
LIMIT 1;

-- PART C - RULES THAT MUST SUCCEED (run C01 to C06 in ORDER, in the SAME tab; everything is rolled back at the end)

-- C01 | Start a transaction
START TRANSACTION;

-- C02 | Order 146 and its PENDING payment BEFORE adding an order line
SELECT o.order_id, o.order_total, p.amount AS payment_amount, p.payment_status
FROM orders AS o
INNER JOIN payments AS p ON p.order_id = o.order_id
WHERE o.order_id = 146;

-- C03 | Add one order line (2 units) to order 146 - the triggers update the order total and the pending payment
INSERT INTO order_items (order_id, product_id, product_name_snapshot, unit_price_snapshot, quantity, line_total)
SELECT 146, product_id, product_name, unit_price, 2, unit_price * 2
FROM products
WHERE product_status = 'ACTIVE'
  AND product_id NOT IN (SELECT product_id FROM order_items WHERE order_id = 146)
ORDER BY product_id
LIMIT 1;

-- C04 | Order 146 AFTER the new line: total, payment amount and the sum of its lines
SELECT o.order_id, o.order_total, p.amount AS payment_amount,
       (SELECT SUM(line_total) FROM order_items WHERE order_id = o.order_id) AS sum_of_lines
FROM orders AS o
INNER JOIN payments AS p ON p.order_id = o.order_id
WHERE o.order_id = 146;

-- C05 | Undo everything from C03
ROLLBACK;

-- C06 | Order 146 after ROLLBACK
SELECT o.order_id, o.order_total, p.amount AS payment_amount
FROM orders AS o
INNER JOIN payments AS p ON p.order_id = o.order_id
WHERE o.order_id = 146;

-- PART D - STORED PROCEDURE sp_reduce_inventory (run S01 to S07 in ORDER; S05 puts the stock back)

-- S01 | Stock of product 1 in warehouse 10 BEFORE
SELECT inventory_id, product_id, warehouse_id, quantity_available
FROM inventory
WHERE product_id = 1 AND warehouse_id = 10;

-- S02 | Call the procedure: sell 1 unit
CALL sp_reduce_inventory(1, 10, 1);

-- S03 | Stock AFTER the call
SELECT inventory_id, product_id, warehouse_id, quantity_available
FROM inventory
WHERE product_id = 1 AND warehouse_id = 10;

-- S04 | ERROR 1644 - sell more than the stock
CALL sp_reduce_inventory(1, 10, 100000);

-- S05 | Put the unit back (restore the original stock)
UPDATE inventory
SET quantity_available = quantity_available + 1
WHERE product_id = 1 AND warehouse_id = 10;

-- S06 | Stock after the restore
SELECT inventory_id, product_id, warehouse_id, quantity_available
FROM inventory
WHERE product_id = 1 AND warehouse_id = 10;

-- S07 | ERROR 1644 - quantity zero
CALL sp_reduce_inventory(1, 10, 0);

-- PART E - DATA-QUALITY AUDIT (run once; every row must show 0)

-- A01 | Audit of 23 integrity rules
SELECT 'order_total differs from sum of order lines' AS audit_check, COUNT(*) AS violations
FROM orders o
WHERE o.order_total <> (SELECT COALESCE(SUM(line_total),0) FROM order_items i WHERE i.order_id = o.order_id)
UNION ALL SELECT 'order without order lines', COUNT(*) FROM orders o
WHERE NOT EXISTS (SELECT 1 FROM order_items i WHERE i.order_id = o.order_id)
UNION ALL SELECT 'order without payment', COUNT(*) FROM orders o
WHERE NOT EXISTS (SELECT 1 FROM payments p WHERE p.order_id = o.order_id)
UNION ALL SELECT 'payment amount differs from order total', COUNT(*)
FROM payments p JOIN orders o ON o.order_id = p.order_id WHERE p.amount <> o.order_total
UNION ALL SELECT 'paid order without SUCCESS payment', COUNT(*)
FROM orders o JOIN payments p ON p.order_id = o.order_id
WHERE o.order_status IN ('PAID','PROCESSING','SHIPPED','DELIVERED') AND p.payment_status <> 'SUCCESS'
UNION ALL SELECT 'REFUNDED order without REFUNDED payment', COUNT(*)
FROM orders o JOIN payments p ON p.order_id = o.order_id
WHERE o.order_status = 'REFUNDED' AND p.payment_status <> 'REFUNDED'
UNION ALL SELECT 'payment dated before its order', COUNT(*)
FROM payments p JOIN orders o ON o.order_id = p.order_id WHERE p.paid_at < o.order_date
UNION ALL SELECT 'order placed before customer account', COUNT(*)
FROM orders o JOIN users u ON u.user_id = o.user_id WHERE o.order_date < u.created_at
UNION ALL SELECT 'order placed before product existed', COUNT(*)
FROM order_items oi JOIN orders o ON o.order_id = oi.order_id JOIN products p ON p.product_id = oi.product_id
WHERE o.order_date < p.created_at
UNION ALL SELECT 'seller joined before owner account', COUNT(*)
FROM sellers s JOIN users u ON u.user_id = s.user_id WHERE s.joined_at < u.created_at
UNION ALL SELECT 'product created before seller joined', COUNT(*)
FROM products p JOIN sellers s ON s.seller_id = p.seller_id WHERE p.created_at < s.joined_at
UNION ALL SELECT 'product of a non-verified seller', COUNT(*)
FROM products p JOIN sellers s ON s.seller_id = p.seller_id WHERE s.verification_status <> 'VERIFIED'
UNION ALL SELECT 'seller owned by a non-active user', COUNT(*)
FROM sellers s JOIN users u ON u.user_id = s.user_id WHERE u.account_status <> 'ACTIVE'
UNION ALL SELECT 'review without a delivered purchase', COUNT(*)
FROM reviews r WHERE NOT EXISTS (
    SELECT 1 FROM order_items oi JOIN orders o ON o.order_id = oi.order_id
    WHERE o.user_id = r.user_id AND oi.product_id = r.product_id AND o.order_status = 'DELIVERED')
UNION ALL SELECT 'review dated before the order', COUNT(*)
FROM reviews r WHERE r.review_date < (
    SELECT MIN(o.order_date) FROM order_items oi JOIN orders o ON o.order_id = oi.order_id
    WHERE o.user_id = r.user_id AND oi.product_id = r.product_id)
UNION ALL SELECT 'cart created before customer account', COUNT(*)
FROM carts c JOIN users u ON u.user_id = c.user_id WHERE c.created_at < u.created_at
UNION ALL SELECT 'cart item added before its cart', COUNT(*)
FROM cart_items ci JOIN carts c ON c.cart_id = ci.cart_id WHERE ci.added_at < c.created_at
UNION ALL SELECT 'cart item added before product existed', COUNT(*)
FROM cart_items ci JOIN products p ON p.product_id = ci.product_id WHERE ci.added_at < p.created_at
UNION ALL SELECT 'customer with more than one ACTIVE cart', COUNT(*)
FROM (SELECT user_id FROM carts WHERE cart_status = 'ACTIVE' GROUP BY user_id HAVING COUNT(*) > 1) t
UNION ALL SELECT 'ACTIVE product with zero stock', COUNT(*)
FROM products p WHERE p.product_status = 'ACTIVE'
  AND (SELECT COALESCE(SUM(quantity_available),0) FROM inventory i WHERE i.product_id = p.product_id) = 0
UNION ALL SELECT 'OUT_OF_STOCK product with stock', COUNT(*)
FROM products p WHERE p.product_status = 'OUT_OF_STOCK'
  AND (SELECT COALESCE(SUM(quantity_available),0) FROM inventory i WHERE i.product_id = p.product_id) > 0
UNION ALL SELECT 'address with a Chinese city but country Ghana', COUNT(*)
FROM orders WHERE shipping_address REGEXP '(Nanjing|Shenzhen|Guangzhou|Shanghai), Ghana$'
UNION ALL SELECT 'record dated in the future',
    (SELECT COUNT(*) FROM orders WHERE order_date > NOW())
  + (SELECT COUNT(*) FROM reviews WHERE review_date > NOW())
  + (SELECT COUNT(*) FROM carts WHERE created_at > NOW());
