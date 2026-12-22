-- File 3: performance testing on its own tables perf_orders and perf_seq.
-- Run multivendor_ecommerce_final.sql first, then run the steps in order.

USE multivendor_ecommerce;

-- PART 0 - ENVIRONMENT

-- P00 | Server version and memory settings
SELECT VERSION() AS mysql_version,
       ROUND(@@innodb_buffer_pool_size / 1024 / 1024) AS innodb_buffer_pool_mb,
       @@innodb_flush_log_at_trx_commit AS flush_log_setting,
       @@datadir AS data_folder;

-- PART 1 - BUILD A LARGER TEST TABLE (500,000 rows). perf_orders has NO index except its primary key.

-- P01a | Create the helper table perf_seq (numbers 1 to 1000)
-- (If you are repeating the tests, run P30a and P30b at the bottom first.)
CREATE TABLE perf_seq (n INT PRIMARY KEY);

-- P01b | Fill perf_seq with the numbers 1 to 1000
INSERT INTO perf_seq
WITH RECURSIVE seq AS (SELECT 1 AS n UNION ALL SELECT n + 1 FROM seq WHERE n < 1000)
SELECT n FROM seq;

-- P02 | Create the test table perf_orders (primary key only, no other index)
CREATE TABLE perf_orders (
    order_id     BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id      INT NOT NULL,
    order_status VARCHAR(12) NOT NULL,
    order_total  DECIMAL(12,2) NOT NULL,
    order_date   DATETIME NOT NULL
) ENGINE=InnoDB;

-- P03 | Fill perf_orders with 500,000 rows (this can take 10 to 60 seconds - wait for it)
INSERT INTO perf_orders (user_id, order_status, order_total, order_date)
SELECT 1 + MOD(a.n * 7919 + b.n * 104729, 20000),
       ELT(1 + MOD(a.n + b.n, 5), 'PENDING','PAID','SHIPPED','DELIVERED','CANCELLED'),
       ROUND(5 + MOD(a.n * b.n * 37, 99500) / 100, 2),
       TIMESTAMP('2024-01-01') + INTERVAL MOD(a.n * b.n + b.n, 1000) DAY + INTERVAL MOD(b.n * 31, 86400) SECOND
FROM perf_seq AS a
INNER JOIN perf_seq AS b ON b.n <= 500;

-- P04a | Refresh the table statistics (MySQL keeps old size numbers for up to 24 hours)
ANALYZE TABLE perf_orders;

-- P04b | Rows and size of perf_orders (no secondary index yet)
SELECT COUNT(*) AS row_count,
       (SELECT ROUND(data_length / 1048576, 1) FROM information_schema.tables WHERE table_schema = 'multivendor_ecommerce' AND table_name = 'perf_orders') AS data_mb,
       (SELECT ROUND(index_length / 1048576, 1) FROM information_schema.tables WHERE table_schema = 'multivendor_ecommerce' AND table_name = 'perf_orders') AS index_mb
FROM perf_orders;

-- TEST 1 - Find one customer's orders: NO index, then a single-column index on user_id

-- P05 | EXPLAIN without an index
EXPLAIN SELECT COUNT(*) AS orders_count, SUM(order_total) AS total_value
FROM perf_orders
WHERE user_id = 12345;

-- P06 | TIME: the query without an index (run twice, read the second run)
SELECT COUNT(*) AS orders_count, SUM(order_total) AS total_value
FROM perf_orders
WHERE user_id = 12345;

-- P07 | Create the index on user_id (note how long it takes)
CREATE INDEX idx_perf_user ON perf_orders (user_id);

-- P08 | EXPLAIN with the index
EXPLAIN SELECT COUNT(*) AS orders_count, SUM(order_total) AS total_value
FROM perf_orders
WHERE user_id = 12345;

-- P09 | TIME: the same query with the index (run twice, read the second run)
SELECT COUNT(*) AS orders_count, SUM(order_total) AS total_value
FROM perf_orders
WHERE user_id = 12345;

-- TEST 2 - Status and date range: single-column index versus composite index

-- P10 | TIME: status + one month, with only the user_id index (run twice, read the second run)
SELECT COUNT(*) AS orders_count, SUM(order_total) AS total_value
FROM perf_orders
WHERE order_status = 'DELIVERED'
  AND order_date >= '2025-01-01' AND order_date < '2025-02-01';

-- P11 | Create a single-column index on order_status
CREATE INDEX idx_perf_status ON perf_orders (order_status);

-- P12 | TIME: the same query with the single-column status index (run twice, read the second run)
SELECT COUNT(*) AS orders_count, SUM(order_total) AS total_value
FROM perf_orders
WHERE order_status = 'DELIVERED'
  AND order_date >= '2025-01-01' AND order_date < '2025-02-01';

-- P13 | Create the composite index (order_status, order_date)
CREATE INDEX idx_perf_status_date ON perf_orders (order_status, order_date);

-- P14 | EXPLAIN with the composite index
EXPLAIN SELECT COUNT(*) AS orders_count, SUM(order_total) AS total_value
FROM perf_orders
WHERE order_status = 'DELIVERED'
  AND order_date >= '2025-01-01' AND order_date < '2025-02-01';

-- P15 | TIME: the same query with the composite index (run twice, read the second run)
SELECT COUNT(*) AS orders_count, SUM(order_total) AS total_value
FROM perf_orders
WHERE order_status = 'DELIVERED'
  AND order_date >= '2025-01-01' AND order_date < '2025-02-01';

-- TEST 3 - Latest 20 orders of a customer (sorting): user_id index versus (user_id, order_date) index

-- P16 | EXPLAIN with only the user_id index
EXPLAIN SELECT order_id, order_date, order_total
FROM perf_orders
WHERE user_id = 12345
ORDER BY order_date DESC
LIMIT 20;

-- P17 | Create the composite index (user_id, order_date)
CREATE INDEX idx_perf_user_date ON perf_orders (user_id, order_date);

-- P18 | EXPLAIN with the composite index
EXPLAIN SELECT order_id, order_date, order_total
FROM perf_orders
WHERE user_id = 12345
ORDER BY order_date DESC
LIMIT 20;

-- P19 | TIME: the query with the composite index (run twice, read the second run)
SELECT order_id, order_date, order_total
FROM perf_orders
WHERE user_id = 12345
ORDER BY order_date DESC
LIMIT 20;

-- TEST 4 - A function on the column stops the index from being used

-- P20 | Create an index on order_date
CREATE INDEX idx_perf_date ON perf_orders (order_date);

-- P21 | EXPLAIN: month filter written with DATE_FORMAT (function on the column)
EXPLAIN SELECT COUNT(*) AS orders_count
FROM perf_orders
WHERE DATE_FORMAT(order_date, '%Y-%m') = '2025-03';

-- P22 | TIME: the DATE_FORMAT version (run twice, read the second run)
SELECT COUNT(*) AS orders_count
FROM perf_orders
WHERE DATE_FORMAT(order_date, '%Y-%m') = '2025-03';

-- P23 | EXPLAIN: the same month written as a date range
EXPLAIN SELECT COUNT(*) AS orders_count
FROM perf_orders
WHERE order_date >= '2025-03-01' AND order_date < '2025-04-01';

-- P24 | TIME: the date-range version (run twice, read the second run)
SELECT COUNT(*) AS orders_count
FROM perf_orders
WHERE order_date >= '2025-03-01' AND order_date < '2025-04-01';

-- PART 5 - COST OF INDEXES AND THE REAL PROJECT DATABASE

-- P25a | Refresh the statistics again
ANALYZE TABLE perf_orders;

-- P25b | Size of the table and its 5 indexes
SELECT ROUND(data_length / 1048576, 1) AS data_mb,
       ROUND(index_length / 1048576, 1) AS index_mb,
       ROUND(index_length / data_length, 2) AS index_to_data_ratio
FROM information_schema.tables
WHERE table_schema = 'multivendor_ecommerce' AND table_name = 'perf_orders';

-- P26 | TIME: write cost - insert 50,000 more rows with all 5 indexes in place
INSERT INTO perf_orders (user_id, order_status, order_total, order_date)
SELECT 1 + MOD(a.n * 7919 + b.n * 104729, 20000), 'PAID', 10.00, TIMESTAMP('2025-06-01') + INTERVAL b.n MINUTE
FROM perf_seq AS a INNER JOIN perf_seq AS b ON b.n <= 50
WHERE a.n <= 1000;

-- P27 | Real project database: EXPLAIN of the customer order history query
EXPLAIN SELECT order_id, order_number, order_total, order_date
FROM orders
WHERE user_id = 25
ORDER BY order_date DESC;

-- P28 | Real project database: EXPLAIN of the product search by category and status
EXPLAIN SELECT product_id, product_name, unit_price
FROM products
WHERE category_id = 5 AND product_status = 'ACTIVE';

-- P29 | Real project database: EXPLAIN of the order summary view with a join (look at the key column of each row)
EXPLAIN SELECT * FROM vw_order_payment_summary WHERE order_status = 'DELIVERED' AND order_date >= '2026-01-01';

-- PART 6 - CLEAN UP (run last; removes only the test tables)

-- P30a | Remove the test table perf_orders
DROP TABLE IF EXISTS perf_orders;

-- P30b | Remove the helper table perf_seq (your project tables are untouched)
DROP TABLE IF EXISTS perf_seq;
