-- ==============================================================================
-- 05_business_questions.sql: Five business questions on the Olist star schema
-- Engine : DuckDB
-- Run    : after the pipeline has built dims, fact and marts
-- Rules  : - Orders with status 'canceled' or 'unavailable' are excluded.
--          - Revenue = item price (freight is reported separately).
--          - Order-level fields repeat on every item row of the fact table,
--            so order-level questions collapse to one row per order first.
-- ===========================================================================

-- ==============================================================================
-- Q1. How is revenue growing month over month?
--     Monthly revenue, MoM growth %, running total, 3-month moving average.
--     Note: the first and last months of the dataset are partial, so growth
--     percentages there are misleading. Filter them out if they distort the view.
-- ===========================================================================

WITH month_sales AS (
    SELECT
        year_month,
        SUM(revenue) AS monthly_revenue
    FROM mart_sales_monthly_category
    WHERE year_month NOT IN ('2016-09', '2016-10', '2016-12', '2018-09')   
    GROUP BY year_month
)
SELECT
    year_month,
    monthly_revenue,
    LAG(monthly_revenue) OVER (ORDER BY year_month)                     AS previous_month_revenue,
    ROUND(
        100 * (monthly_revenue - LAG(monthly_revenue) OVER (ORDER BY year_month))
        / NULLIF(LAG(monthly_revenue) OVER (ORDER BY year_month), 0), 2
    )                                                                   AS mom_growth_pct,
    SUM(monthly_revenue) OVER (
        ORDER BY year_month
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    )::DECIMAL(14,2)                                                    AS running_total,
    ROUND(AVG(monthly_revenue) OVER (
        ORDER BY year_month
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    ), 2)::DECIMAL(14,2)                                                AS moving_avg_3m    
FROM month_sales
ORDER BY year_month;


-- ===========================================================================
-- Q2. How well do we deliver, and does lateness hurt reviews?
--     Delivered orders only. One row per order (fact repeats order fields per item).
-- ============================================================================

WITH delivered_orders AS (
    SELECT
    order_id,
    MAX(review_score)           AS review_score,            --values are the same for every item in an order
    BOOL_OR(is_late_delivery)   AS is_late_delivery,
    BOOL_OR(is_late_shipment)   AS is_late_shipment, 
    MAX(delivery_days)          AS delivery_days            --values are the same for every item in an order
    FROM fact_order_items
    WHERE order_status = 'delivered' AND is_late_delivery IS NOT NULL AND delivery_days IS NOT NULL
    GROUP BY order_id
)
SELECT
    CASE
        WHEN is_late_delivery THEN 'Late Delivery'
        ELSE 'On-Time Delivery'
    END                                                                         AS delivery_status,
    COUNT(*)                                                                    AS delivered_orders,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)                          AS pct_of_orders,
    ROUND(100.0 * COUNT(*) FILTER (WHERE is_late_shipment)
          / NULLIF(COUNT(*) FILTER (WHERE is_late_shipment IS NOT NULL), 0), 2) AS late_shipment_pct,
    ROUND(AVG(delivery_days), 1)                                                AS avg_delivery_days,
    ROUND(AVG(review_score), 2)                                                 AS avg_review_score,
    ROUND(100.0 * COUNT(*) FILTER (WHERE review_score = 1)
          / NULLIF(COUNT(review_score), 0), 2)                                  AS one_star_pct,
    ROUND(100.0 * COUNT(*) FILTER (WHERE review_score = 5)
          / NULLIF(COUNT(review_score), 0), 2)                                  AS five_star_pct
FROM delivered_orders
GROUP BY is_late_delivery
ORDER BY is_late_delivery;


-- ==========================================================================
-- Q3. Who are our best customers, and how many come back?
--     Customers are identified by customer_unique_id (customer_id is per order).
-- ===========================================================================

WITH customer_orders AS (
    SELECT
        dc.customer_unique_id,
        COUNT(*)                                AS total_items,
        COUNT(DISTINCT foi.order_id)            AS total_orders,
        SUM(foi.price)                          AS life_time_spend,
        MIN(foi.order_purchase_timestamp)       AS first_order_at,
        MAX(foi.order_purchase_timestamp)       AS last_order_at
    FROM fact_order_items AS foi
    INNER JOIN dim_customers AS dc
        ON foi.customer_id = dc.customer_id
    WHERE foi.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY dc.customer_unique_id
)
SELECT
    CASE
        WHEN total_orders = 1 THEN 'One-time'
        WHEN total_orders = 2 THEN 'Repeat'
        ELSE 'Loyal'
    END                                                                       AS customer_segment,
    COUNT(*)                                                                  AS customers,
    ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)                          AS pct_of_customers,
    SUM(total_orders)                                                         AS orders,
    SUM(life_time_spend)::DECIMAL(12,2)                                       AS total_revenue,
    ROUND(100 * SUM(life_time_spend) / SUM(SUM(life_time_spend)) OVER (), 2)  AS pct_of_revenue,
    ROUND(AVG(life_time_spend), 2)                                            AS avg_ltv
    FROM customer_orders
    GROUP BY customer_segment
    ORDER BY MIN(total_orders); 


-- =====================================================================
-- Q4. Which product categories matter most, and how concentrated is revenue?
-- =====================================================================

WITH category_totals AS (
    SELECT
    product_category,
    SUM(orders)::INTEGER                                AS total_orders,
    SUM(items_sold)::INTEGER                             AS total_items_sold,
    SUM(revenue)::DECIMAL(12,2)                         AS total_revenue,
    ROUND(SUM(revenue) / NULLIF(SUM(items_sold), 0), 2)  AS avg_item_price
FROM mart_sales_monthly_category
GROUP BY product_category
), 
pareto_calc AS (
    -- Rank categories and compute individual + cumulative revenue shares
    SELECT
    ROW_NUMBER() OVER(ORDER BY total_revenue DESC, product_category)     AS category_rank,
    product_category,
    total_orders,
    total_items_sold,
    total_revenue,
    avg_item_price,
    ROUND(100 * total_revenue / SUM(total_revenue) OVER(), 2)            AS revenue_share_pct,
    ROUND(100 * SUM(total_revenue) OVER(ORDER BY total_revenue DESC, product_category
                                        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
        / SUM(total_revenue) OVER(), 2)                                  AS cumulative_revenue_pct
FROM category_totals
)
SELECT
    category_rank,
    product_category,
    total_orders,
    total_items_sold,
    total_revenue,
    avg_item_price,
    revenue_share_pct,
    cumulative_revenue_pct,
    CASE
        WHEN cumulative_revenue_pct <= 80.0 THEN 'A - Core (Top 80%)'
        WHEN cumulative_revenue_pct <= 95.0 THEN 'B - Mid-Tail (80-95%)'
        ELSE 'C - Long Tail (Bottom 5%)'
    END AS pareto_tier
FROM pareto_calc
ORDER BY category_rank;



-- =====================================================================
-- Q5. Which sellers are strong, and which are a risk?
--     Uses mart_seller_logistics_scorecard (one row per seller).
-- =====================================================================

-- --------------------------------------------------------------------
-- 5.1 Marketplace Health by Seller Performance Tier
-- --------------------------------------------------------------------

SELECT
    performance_tier,
    COUNT(*)                                                AS sellers,
    ROUND(100 * COUNT(*)/SUM(COUNT(*)) OVER(), 2)           AS pct_of_sellers,
    SUM(orders)                                             AS total_orders,
    SUM(revenue)                                            AS total_revenue,
    ROUND(100 * SUM(revenue)/SUM(SUM(revenue)) OVER(), 2)   AS pct_of_revenue,
    ROUND(AVG(avg_review_score), 2)                         AS tier_avg_review,
    ROUND(AVG(late_shipment_pct), 2)                        AS tier_late_shipment_pct,
    ROUND(AVG(late_delivery_pct), 2)                        AS tier_late_delivery_pct,
FROM mart_seller_logistics_scorecard
GROUP BY performance_tier
ORDER BY 
    CASE performance_tier
        WHEN 'Top Performer'  THEN 1
        WHEN 'Standard'       THEN 2
        WHEN 'Low Volume'      THEN 3
        WHEN 'AT Risk'        THEN 4
        ELSE 5
    END; 

-- --------------------------------------------------------------------
-- 5.2 Actionable Watchlist: Top 10 Strong Sellers & Top 10 At-Risk Sellers
-- --------------------------------------------------------------------

WITH ranked_sellers AS (
    SELECT
    performance_tier,
    ROW_NUMBER() OVER(
        PARTITION BY performance_tier
        ORDER BY revenue DESC, orders DESC
    )                                       AS tier_rank,
    seller_id,
        seller_state,
        orders,
        items_sold,
        revenue,
        avg_review_score,
        late_shipment_pct,
        late_delivery_pct,
        avg_delivery_days
    FROM mart_seller_logistics_scorecard
    WHERE performance_tier IN ('Top Performer', 'At Risk')
)
SELECT
    performance_tier,
    tier_rank,
    seller_id,
    seller_state,
    orders,
    items_sold,
    revenue,
    avg_review_score,
    late_shipment_pct,
    late_delivery_pct,
    avg_delivery_days
FROM ranked_sellers
WHERE tier_rank <= 10
ORDER BY
    CASE performance_tier
        WHEN 'Top Performer' THEN 1
        WHEN 'At Risk'       THEN 2
    END,
    tier_rank;
    









