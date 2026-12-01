-- =============================================================================
-- VALIDATION Scripts for stg_views, dim_tables, Fact_table and analytics_marts
-- =============================================================================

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


-- ---------------------------------------------------------------------
-- FACT_ORDER_ITEMS VALIDATION
-- ---------------------------------------------------------------------

-- 1. Row parity and grain
--    fact_rows must equal stg_rows. A higher number means a join multiplied rows;
--    a lower number means items had no matching order and were dropped.
SELECT
    (SELECT COUNT(*) FROM stg_order_items)                   AS stg_rows,
    COUNT(*)                                                 AS fact_rows,
    COUNT(*) - (SELECT COUNT(*) FROM stg_order_items)        AS row_diff,       -- expect 0
    COUNT(DISTINCT (order_id, order_item_id))                AS distinct_grain_keys,
    COUNT(DISTINCT order_id)                                 AS distinct_orders
FROM fact_order_items;

-- 2. Money parity with staging (all three differences must be 0)
SELECT
    (SELECT SUM(price)         FROM stg_order_items)         AS stg_price,
    SUM(price)                                               AS fact_price,
    SUM(price)         - (SELECT SUM(price)         FROM stg_order_items) AS price_diff,
    SUM(freight_value) - (SELECT SUM(freight_value) FROM stg_order_items) AS freight_diff,
    SUM(item_total)    - (SUM(price) + SUM(freight_value))                AS item_total_diff
FROM fact_order_items;

-- 3. Orphan checks: every foreign key must exist in its dimension (each expects 0)
SELECT 'product'  AS dim, COUNT(*) AS orphans
FROM fact_order_items f LEFT JOIN dim_products  d ON f.product_id = d.product_id
WHERE d.product_id IS NULL
UNION ALL
SELECT 'seller',   COUNT(*)
FROM fact_order_items f LEFT JOIN dim_sellers   d ON f.seller_id = d.seller_id
WHERE d.seller_id IS NULL
UNION ALL
SELECT 'customer', COUNT(*)
FROM fact_order_items f LEFT JOIN dim_customers d ON f.customer_id = d.customer_id
WHERE d.customer_id IS NULL
UNION ALL
SELECT 'date',     COUNT(*)
FROM fact_order_items f LEFT JOIN dim_date      d ON f.purchase_date_key = d.date_key
WHERE d.date_key IS NULL;

-- 4. Required columns must never be NULL (every count expects 0)
SELECT
    COUNT(*) FILTER (WHERE customer_id            IS NULL)      AS null_customer,
    COUNT(*) FILTER (WHERE purchase_date_key      IS NULL)      AS null_date_key,
    COUNT(*) FILTER (WHERE order_purchase_timestamp IS NULL)    AS null_purchase_ts,
    COUNT(*) FILTER (WHERE price                  IS NULL)      AS null_price,
    COUNT(*) FILTER (WHERE freight_value          IS NULL)      AS null_freight,
    COUNT(*) FILTER (WHERE order_status           IS NULL)      AS null_status
FROM fact_order_items;

-- 5. Value sanity (each count expects 0)
SELECT
    COUNT(*) FILTER (WHERE price < 0 OR freight_value < 0)             AS negative_money,
    COUNT(*) FILTER (WHERE item_total <> price + freight_value)        AS item_total_mismatch,
    COUNT(*) FILTER (WHERE delivery_days < 0)                          AS negative_delivery_days,
    COUNT(*) FILTER (WHERE review_score NOT BETWEEN 1 AND 5)           AS review_out_of_range
FROM fact_order_items;

-- 6. Date key matches the purchase timestamp (expect 0)
SELECT COUNT(*) AS key_mismatch
FROM fact_order_items
WHERE purchase_date_key <> CAST(STRFTIME(order_purchase_timestamp, '%Y%m%d') AS INTEGER);

-- 7. Derived flags must agree with the dates they come from (each expects 0)
SELECT
    COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL
                       AND (is_late_delivery IS NOT NULL OR delivery_days IS NOT NULL)) AS flags_without_delivery,
    COUNT(*) FILTER (WHERE order_delivered_carrier_date IS NULL
                       AND is_late_shipment IS NOT NULL)                                AS shipment_flag_without_date,
    COUNT(*) FILTER (WHERE is_late_delivery
                       AND order_delivered_customer_date <= order_estimated_delivery_date) AS late_flag_wrong
FROM fact_order_items;

-- 8. One review score per order: the latest-review dedupe must not leave an order
--    with two different scores across its item rows (expect 0 rows)
SELECT order_id, COUNT(DISTINCT review_score) AS distinct_scores
FROM fact_order_items
GROUP BY order_id
HAVING COUNT(DISTINCT review_score) > 1;

-- 9. INFORMATIONAL: how much is missing, so you can document it in the README
SELECT
    COUNT(*)                                                      AS total_rows,
    COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL) AS undelivered_rows,
    COUNT(*) FILTER (WHERE review_score IS NULL)                  AS no_review_rows,
    ROUND(100.0 * COUNT(*) FILTER (WHERE is_late_delivery)
          / NULLIF(COUNT(*) FILTER (WHERE is_late_delivery IS NOT NULL), 0), 2) AS late_delivery_pct,
    ROUND(100.0 * COUNT(*) FILTER (WHERE is_late_shipment)
          / NULLIF(COUNT(*) FILTER (WHERE is_late_shipment IS NOT NULL), 0), 2) AS late_shipment_pct
FROM fact_order_items;

-- 10. INFORMATIONAL: status mix and date range
SELECT order_status, COUNT(*) AS row_count
FROM fact_order_items
GROUP BY order_status
ORDER BY row_count DESC;

SELECT MIN(order_purchase_timestamp) AS first_purchase,
       MAX(order_purchase_timestamp) AS last_purchase
FROM fact_order_items;


-- ---------------------------------------------------------------------
-- ANALYTICS_MART VALIDATIONS
-- ---------------------------------------------------------------------
-- ---------------------------------------------------------------------
-- MART 1: MART_SALES_MONTHLY_CATEGORY
-- ---------------------------------------------------------------------

-- 1. Revenue ties back to the fact (diff must be 0)
SELECT
    (SELECT SUM(price) FROM fact_order_items
        WHERE order_status NOT IN ('canceled','unavailable'))   AS fact_revenue,
    SUM(revenue)                                                AS mart_revenue
FROM mart_sales_monthly_category;

-- 2. Items tie back too (diff must be 0)
SELECT
    (SELECT COUNT(*) FROM fact_order_items
        WHERE order_status NOT IN ('canceled','unavailable'))   AS fact_items,
    SUM(items_sold)                                             AS mart_items
FROM mart_sales_monthly_category;

-- 3. No duplicate grain rows (expect 0 rows)
SELECT 
    year_month,
    product_category, 
    COUNT(*)
FROM mart_sales_monthly_category
GROUP BY 1, 2 
HAVING COUNT(*) > 1;

-- ---------------------------------------------------------------------
-- MART 1: MART_SELLER_LOGISTICS_SCORECARD
-- ---------------------------------------------------------------------

-- 1. One row per seller (expect 0 rows)
SELECT 
    seller_id, 
    COUNT(*) FROM mart_seller_logistics_scorecard 
GROUP BY seller_id HAVING COUNT(*) > 1;

-- 2. Revenue ties to the fact (diff must be 0)
SELECT 
    (SELECT SUM(price) FROM fact_order_items
        WHERE order_status NOT IN ('canceled','unavailable')) AS fact_revenue,
    SUM(revenue) AS mart_revenue
FROM mart_seller_logistics_scorecard;

-- 3. Percentages in range (expect 0)
SELECT 
    COUNT(*) FROM mart_seller_logistics_scorecard
WHERE late_shipment_pct NOT BETWEEN 0 AND 100 OR late_delivery_pct NOT BETWEEN 0 AND 100;

-- 4. Tier mix (informational, for the README)
SELECT performance_tier, COUNT(*) FROM mart_seller_logistics_scorecard GROUP BY 1 ORDER BY 2 DESC;















