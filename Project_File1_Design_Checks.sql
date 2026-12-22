-- File 1: design checks (read-only queries). Run multivendor_ecommerce_final.sql first.

USE multivendor_ecommerce;

-- D01 | List of tables and views
SELECT table_name, table_type
FROM information_schema.tables
WHERE table_schema = 'multivendor_ecommerce'
ORDER BY table_type, table_name;

-- D02 | Number of rows in every table
SELECT 'users' AS table_name, COUNT(*) AS total_records FROM users
UNION ALL SELECT 'sellers', COUNT(*) FROM sellers
UNION ALL SELECT 'categories', COUNT(*) FROM categories
UNION ALL SELECT 'products', COUNT(*) FROM products
UNION ALL SELECT 'warehouses', COUNT(*) FROM warehouses
UNION ALL SELECT 'inventory', COUNT(*) FROM inventory
UNION ALL SELECT 'carts', COUNT(*) FROM carts
UNION ALL SELECT 'cart_items', COUNT(*) FROM cart_items
UNION ALL SELECT 'orders', COUNT(*) FROM orders
UNION ALL SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL SELECT 'payments', COUNT(*) FROM payments
UNION ALL SELECT 'reviews', COUNT(*) FROM reviews;

-- D03 | Structure of the orders table
DESCRIBE orders;

-- D04 | Structure of the order_items table
DESCRIBE order_items;

-- D05 | All foreign keys (relationships)
SELECT kcu.table_name AS child_table, kcu.column_name AS child_column,
       kcu.referenced_table_name AS parent_table, kcu.referenced_column_name AS parent_column,
       rc.delete_rule, rc.update_rule
FROM information_schema.key_column_usage AS kcu
JOIN information_schema.referential_constraints AS rc
  ON rc.constraint_schema = kcu.constraint_schema AND rc.constraint_name = kcu.constraint_name
WHERE kcu.table_schema = 'multivendor_ecommerce' AND kcu.referenced_table_name IS NOT NULL
ORDER BY kcu.table_name, kcu.column_name;

-- D06 | All CHECK constraints
SELECT tc.table_name, tc.constraint_name, cc.check_clause
FROM information_schema.table_constraints AS tc
JOIN information_schema.check_constraints AS cc
  ON cc.constraint_schema = tc.constraint_schema AND cc.constraint_name = tc.constraint_name
WHERE tc.table_schema = 'multivendor_ecommerce' AND tc.constraint_type = 'CHECK'
ORDER BY tc.table_name, tc.constraint_name;

-- D07 | Indexes on the main tables
SELECT table_name, index_name, seq_in_index, column_name, non_unique
FROM information_schema.statistics
WHERE table_schema = 'multivendor_ecommerce'
  AND table_name IN ('orders','products','inventory','reviews','order_items')
ORDER BY table_name, index_name, seq_in_index;

-- D08 | Triggers
SELECT trigger_name, event_manipulation AS event, event_object_table AS on_table, action_timing AS timing
FROM information_schema.triggers
WHERE trigger_schema = 'multivendor_ecommerce'
ORDER BY event_object_table, trigger_name;

-- D09 | Stored procedure
SELECT routine_name, routine_type
FROM information_schema.routines
WHERE routine_schema = 'multivendor_ecommerce';

-- D10 | Size of every table (data and index)
SELECT table_name,
       ROUND(data_length / 1024)  AS data_kb,
       ROUND(index_length / 1024) AS index_kb
FROM information_schema.tables
WHERE table_schema = 'multivendor_ecommerce' AND table_type = 'BASE TABLE'
ORDER BY data_length DESC;

-- D11 | Create statement of the orders table
SHOW CREATE TABLE orders;
