
-- =====================================================================
-- 04_MARTS.SQL: Analytical Data Marts
-- Built on top of the validated Kimball Core Star Schema
-- =====================================================================

-- ---------------------------------------------------------------------
-- MART 1: MART_SALES_MONTHLY_CATEGORY
-- Grain: One row per (year_month, product_category)
-- Business Rule: Excludes 'canceled' and 'unavailable' orders so revenue,
--                freight, and volume reflect realized commercial demand.
-- Note: Period-over-period growth (MoM) and moving averages are kept out
--       of this base aggregate and calculated via window functions in
--       downstream analytical queries.
-- ---------------------------------------------------------------------

CREATE OR REPLACE TABLE mart_sales_monthly_category AS 
    SELECT
        d.year_month,
        dp.product_category,
        COUNT(DISTINCT foi.order_id)::INTEGER               AS orders,
        COUNT(foi.*)                                        AS items_sold,
        SUM(foi.price)::DECIMAL(38,2)                       AS revenue,
        SUM(foi.freight_value)::DECIMAL(12,2)               AS freight,
        ROUND(AVG(foi.price),2)::DECIMAL(12,2)              AS avg_item_price
    FROM fact_order_items AS foi
    INNER JOIN dim_date AS d
        ON foi.purchase_date_key = d.date_key
    INNER JOIN dim_products AS dp
        ON foi.product_id = dp.product_id
    WHERE foi.order_status NOT IN ('canceled','unavailable')
    GROUP BY 
    d.year_month,
    dp.product_category
    ORDER BY
    d.year_month,
    revenue DESC;




