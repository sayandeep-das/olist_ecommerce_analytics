-- =====================================================================
-- VALIDATION (optional): uncomment and run after the build.
-- =====================================================================

-- Row counts vs source (a lower number means the WHERE filters dropped rows)
SELECT 'customers'   AS tbl,    COUNT(*) AS row_count 
                                         FROM stg_customers         -- 99,441
UNION ALL SELECT 'orders',      COUNT(*) FROM stg_orders            -- 99,441
UNION ALL SELECT 'order_items', COUNT(*) FROM stg_order_items       -- 112,650
UNION ALL SELECT 'products',    COUNT(*) FROM stg_products          -- 32,951
UNION ALL SELECT 'sellers',     COUNT(*) FROM stg_sellers           -- 3,095
UNION ALL SELECT 'payments',    COUNT(*) FROM stg_order_payments    -- 103,886
UNION ALL SELECT 'reviews',     COUNT(*) FROM stg_order_reviews;    -- 99,224

-- Date parsing check: null_purchase must be 0
SELECT COUNT(*) AS total,
       COUNT(*) FILTER (WHERE order_purchase_timestamp IS NULL)       AS null_purchase,
       COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL)  AS null_delivered
FROM stg_orders;

-- Review duplicates check
SELECT COUNT(*) AS total_rows,
       COUNT(DISTINCT review_id) AS distinct_reviews,
       COUNT(DISTINCT order_id)  AS distinct_orders
FROM stg_order_reviews;