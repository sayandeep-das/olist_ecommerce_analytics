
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


-- ---------------------------------------------------------------------
-- MART 2: MART_SELLER_LOGISTICS_SCORECARD
-- Grain: One row per seller (seller_id)
-- Definitions:
--   * Late Shipment: order_delivered_carrier_date > shipping_limit_date.
--     Measures whether the seller handed the package to the carrier on time
--     (directly attributable to the seller).
--   * Late Delivery: order_delivered_customer_date > order_estimated_delivery_date.
--     Measures end-to-end arrival to the customer (influenced by carrier transit
--     and geography, not solely the seller).
--   * Review Attribution: Olist collects reviews at the order level. If an order
--     contains items from multiple sellers, that order's review score is attributed
--     once to each participating seller.
-- ---------------------------------------------------------------------


CREATE OR REPLACE TABLE mart_seller_logistics_scorecard AS
WITH seller_orders AS (
    -- Step 1: Collapse line items to one row per (seller_id, order_id)
    -- so multi-item orders are weighted once for reviews and lateness rates.
    SELECT
    foi.seller_id,
    foi.order_id,
    COUNT(foi.*)                                     AS items_sold,
    SUM(foi.price)                                   AS order_revenue,
    MAX(foi.review_score)                            AS review_score,
    BOOL_OR(foi.is_late_shipment)                    AS is_late_shipment,
    BOOL_OR(foi.is_late_delivery)                    AS is_late_delivery,
    MAX(foi.delivery_days)                           AS delivery_days
    FROM fact_order_items as foi
    WHERE order_status NOT IN ('canceled', 'unavailable')
    GROUP BY foi.seller_id, foi.order_id
),

seller_matrices AS (
    -- Step 2: Aggregate order-level metrics to one row per seller
    SELECT
    ds.seller_id,
    ds.seller_state,
    COUNT(so.order_id)                                    AS orders,
    COALESCE(SUM(so.items_sold), 0)::INTEGER              AS items_sold,
    COALESCE(SUM(so.order_revenue), 0)::DECIMAL(12,2)     AS revenue,
    ROUND(AVG(so.review_score), 2)::DECIMAL(4,2)          AS avg_review_score,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE so.is_late_shipment) / 
        NULLIF(COUNT(*) FILTER(WHERE so.is_late_shipment IS NOT NULL), 0),1
        )::DECIMAL(5,2)                                   AS late_shipment_pct,
    ROUND(
        100. * COUNT(*) FILTER (WHERE so.is_late_delivery) /
        NULLIF(COUNT(*) FILTER(WHERE so.is_late_delivery IS NOT NULL),0),1
        )::DECIMAL(5,2)                                   AS late_delivery_pct,
    ROUND(AVG(so.delivery_days), 1)::DECIMAL(6,1)         AS avg_delivery_days
    FROM seller_orders AS so
    LEFT JOIN dim_sellers AS ds
        ON so.seller_id = ds.seller_id
    GROUP BY ds.seller_id, ds.seller_state
)
SELECT
    seller_id,
    seller_state,
    orders,
    items_sold,
    revenue,
    avg_review_score,
    late_shipment_pct,
    late_delivery_pct,
    avg_delivery_days,
    CASE 
        WHEN orders < 5                                                         THEN 'Low Volume'
        WHEN avg_review_score >= 4.2 AND COALESCE(late_shipment_pct, 0) <= 5.0  THEN 'Top Performer'
        WHEN avg_review_score < 3.5  OR  COALESCE(late_shipment_pct, 0) > 15.0  THEN 'At Risk'
        ELSE 'Standard'
    END AS performance_tier,
    FROM seller_matrices
    ORDER BY
        revenue DESC,
        orders DESC;







