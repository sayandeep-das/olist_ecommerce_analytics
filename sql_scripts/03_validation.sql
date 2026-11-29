-- =====================================================================
-- VALIDATION Scripts for stag_views, dim_tables and Fact_table
-- =====================================================================

-- ---------------------------------------------------------------------
-- STG_VIEWS VALIDATIONS
-- ---------------------------------------------------------------------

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

-- ---------------------------------------------------------------------
-- DIM_CUSTOMERS VALIDATION
-- ---------------------------------------------------------------------

-- 1. Row count parity (stg_customers vs dim_customers = 99,441),
--    Primary Key uniqueness, and Repeat Buyer verification
SELECT
    (SELECT COUNT(*) FROM stg_customers) AS stg_row_count,
    COUNT(*)                             AS dim_row_count,
    COUNT(DISTINCT customer_id)          AS distinct_customer_ids,
    COUNT(DISTINCT customer_unique_id)   AS distinct_unique_people,
    COUNT(*) - COUNT(DISTINCT customer_unique_id) AS repeat_order_rows
FROM dim_customers;

-- 2. Macro region mapping check (Ensure 0 'Unknown' states)
SELECT
    customer_region,
    COUNT(*) AS row_count
FROM dim_customers
GROUP BY customer_region
ORDER BY row_count DESC;

SELECT 
    customer_state, 
    COUNT(*) AS row_count
FROM dim_customers
WHERE customer_region = 'Unknown'
GROUP BY customer_state;          -- expect 0 rows

-- ---------------------------------------------------------------------
-- DIM_SELLERS VALIDATION
-- ---------------------------------------------------------------------

-- 1. Row count parity (stg_sellers vs dim_sellers = 3,095) and PK uniqueness
SELECT
    (SELECT COUNT(*) FROM stg_sellers) AS stg_row_count,
    COUNT(*)                           AS dim_row_count,
    COUNT(DISTINCT seller_id)          AS distinct_seller_ids
FROM dim_sellers;

-- 2. Macro region mapping check (Ensure 0 'Unknown' states)
SELECT
    seller_region,
    COUNT(*) AS row_count
FROM dim_sellers
GROUP BY seller_region
ORDER BY row_count DESC;

-- 3. Audit messy seller_city entries (slashes, digits, hyphens) to document in README
SELECT DISTINCT 
    seller_city, 
    seller_state
FROM 
    dim_sellers
WHERE regexp_matches(seller_city, '[/0-9-]')
ORDER BY seller_city;

-- ---------------------------------------------------------------------
-- DIM_PRODUCTS VALIDATION
-- ---------------------------------------------------------------------

-- 1. Row count parity (32,951), PK uniqueness, and 'Unknown' category count
SELECT
    (SELECT COUNT(*) FROM stg_products)                  AS stg_row_count,
    COUNT(*)                                             AS dim_row_count,
    COUNT(DISTINCT product_id)                           AS distinct_product_ids,
    COUNT(*) FILTER (WHERE product_category = 'Unknown') AS unknown_category_count,
    COUNT(*) FILTER (WHERE product_weight_g IS NULL)     AS null_weight_count
FROM dim_products;

-- ---------------------------------------------------------------------
-- DIM_DATE VALIDATION
-- ---------------------------------------------------------------------

-- 1. Uniqueness and zero-gap continuity check
--    expected_days must equal total_rows and distinct_date_keys (1,096 for 2016–2018)
SELECT
    MIN(full_date)                              AS min_date,
    MAX(full_date)                              AS max_date,
    COUNT(*)                                    AS total_rows,
    COUNT(DISTINCT date_key)                    AS distinct_date_keys,
    (MAX(full_date) - MIN(full_date)) + 1       AS expected_days,
    COUNT(*) - ((MAX(full_date) - MIN(full_date)) + 1) AS gap_count
FROM dim_date;

-- 2. Verify ISO-8601 week boundary behavior around Jan 1 (calendar year vs iso_year)
SELECT full_date, year, iso_year, week_of_year, day_name
FROM dim_date
WHERE year <> iso_year
ORDER BY full_date;