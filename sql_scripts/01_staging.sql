-- =====================================================================
-- 01_staging.sql: Staging Layer (Zero-Copy Views with Cleaning)
-- Engine : DuckDB
-- Run    : from the repo root (paths below are relative to it)
-- Notes  : - Staging stays faithful to the source; deduplication
--            (e.g. one review per order) happens in the next layer.
--          - Rows with negative price / freight / payment values are
--            dropped (and rows where those values are NULL).
-- =====================================================================


-- ---------------------------------------------------------------------
-- Macro: capitalise the first letter of each word
-- ---------------------------------------------------------------------
CREATE OR REPLACE MACRO initcap(str) AS
CASE
    WHEN str IS NULL THEN NULL
    ELSE (
        [upper(w[1]) || lower(w[2:])
         FOR w IN string_split(trim(str), ' ')
         IF length(w) > 0]
    ).list_aggr('string_agg', ' ')
END;


-- ---------------------------------------------------------------------
-- Macro: parse a timestamp from several possible text layouts
--   1) DD-MM-YYYY HH:MM
--   2) DD-MM-YYYY HH:MM:SS
--   3) ISO (YYYY-MM-DD HH:MM:SS), or an already-typed timestamp
-- Returns NULL if none match.
-- ---------------------------------------------------------------------
CREATE OR REPLACE MACRO parse_ts(x) AS
COALESCE(
    try_strptime(TRIM(x::VARCHAR), '%d-%m-%Y %H:%M'),
    try_strptime(TRIM(x::VARCHAR), '%d-%m-%Y %H:%M:%S'),
    try_cast(TRIM(x::VARCHAR) AS TIMESTAMP)
);


-- ---------------------------------------------------------------------
-- 01. Customers
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW stg_customers AS
SELECT
    TRIM(customer_id)                                       AS customer_id,
    TRIM(customer_unique_id)                                AS customer_unique_id,
    LPAD(TRIM(customer_zip_code_prefix::VARCHAR), 5, '0')   AS customer_zip_code,
    INITCAP(TRIM(customer_city))                            AS customer_city,
    UPPER(TRIM(customer_state))                             AS customer_state
FROM 'raw_dataset/olist_customers_dataset.csv';


-- ---------------------------------------------------------------------
-- 02. Orders
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW stg_orders AS
SELECT
    TRIM(order_id)                                  AS order_id,
    TRIM(customer_id)                               AS customer_id,
    LOWER(TRIM(order_status))                       AS order_status,
    parse_ts(order_purchase_timestamp)              AS order_purchase_timestamp,
    parse_ts(order_approved_at)                     AS order_approved_at,
    parse_ts(order_delivered_carrier_date)          AS order_delivered_carrier_date,
    parse_ts(order_delivered_customer_date)         AS order_delivered_customer_date,
    parse_ts(order_estimated_delivery_date)         AS order_estimated_delivery_date
FROM 'raw_dataset/olist_orders_dataset.csv';


-- ---------------------------------------------------------------------
-- 03. Order Items
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW stg_order_items AS
SELECT
    TRIM(order_id)                      AS order_id,
    order_item_id::INTEGER              AS order_item_id,
    TRIM(product_id)                    AS product_id,
    TRIM(seller_id)                     AS seller_id,
    parse_ts(shipping_limit_date)       AS shipping_limit_date,
    price::DECIMAL(12,2)                AS price,
    freight_value::DECIMAL(12,2)        AS freight_value
FROM 'raw_dataset/olist_order_items_dataset.csv'
WHERE price >= 0
  AND freight_value >= 0;


-- ---------------------------------------------------------------------
-- 04. Products
--     Category: English name -> Portuguese name -> 'Unknown'
--     NOTE: the raw CSV spells these columns "lenght" (source typo).
--           The typo is fixed only in the output column names.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW stg_products AS
SELECT
    TRIM(p.product_id) AS product_id,
    COALESCE(
        INITCAP(REPLACE(TRIM(c.product_category_name_english), '_', ' ')),
        INITCAP(REPLACE(TRIM(p.product_category_name), '_', ' ')),
        'Unknown'
    )                                           AS product_category,
    p.product_name_lenght::INTEGER              AS product_name_length,
    p.product_description_lenght::INTEGER       AS product_description_length,
    p.product_photos_qty::INTEGER               AS product_photos_qty,
    p.product_weight_g::DOUBLE                  AS product_weight_g,
    p.product_length_cm::DOUBLE                 AS product_length_cm,
    p.product_height_cm::DOUBLE                 AS product_height_cm,
    p.product_width_cm::DOUBLE                  AS product_width_cm
FROM 'raw_dataset/olist_products_dataset.csv' AS p
LEFT JOIN 'raw_dataset/product_category_name_translation.csv' AS c
    ON TRIM(p.product_category_name) = TRIM(c.product_category_name);


-- ---------------------------------------------------------------------
-- 05. Sellers
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW stg_sellers AS
SELECT
    TRIM(seller_id)                                         AS seller_id,
    LPAD(TRIM(seller_zip_code_prefix::VARCHAR), 5, '0')     AS seller_zip_code,
    INITCAP(TRIM(seller_city))                              AS seller_city,
    UPPER(TRIM(seller_state))                               AS seller_state
FROM 'raw_dataset/olist_sellers_dataset.csv';


-- ---------------------------------------------------------------------
-- 06. Order Payments
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW stg_order_payments AS
SELECT
    TRIM(order_id)                                          AS order_id,
    payment_sequential::INTEGER                             AS payment_sequential,
    LOWER(REPLACE(TRIM(payment_type), '_', ' '))            AS payment_type,
    payment_installments::INTEGER                           AS payment_installments,
    payment_value::DECIMAL(12,2)                            AS payment_value
FROM 'raw_dataset/olist_order_payments_dataset.csv'
WHERE payment_value >= 0;


-- ---------------------------------------------------------------------
-- 07. Order Reviews
--     NOTE: review_id / order_id are NOT unique in the source data.
--     Keep the latest review per order when building the next layer.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW stg_order_reviews AS
SELECT
    TRIM(review_id)                                     AS review_id,
    TRIM(order_id)                                      AS order_id,
    review_score::INTEGER                               AS review_score,
    NULLIF(TRIM(review_comment_title), '')              AS review_comment_title,
    NULLIF(TRIM(review_comment_message), '')            AS review_comment_message,
    parse_ts(review_creation_date)                      AS review_creation_date,
    parse_ts(review_answer_timestamp)                   AS review_answer_timestamp
FROM 'raw_dataset/olist_order_reviews_dataset.csv';




