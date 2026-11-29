
-- =====================================================================
-- 02_core_star.sql
-- Gold Layer: Kimball Star Schema (Conformed Dimensions + Fact Table)
-- Grain of fct_order_items: 1 row per (order_id, order_item_id)
-- =====================================================================


-- ---------------------------------------------------------------------
-- DEFINE MACRO TO DETERMINE REGION
-- ---------------------------------------------------------------------

CREATE OR REPLACE MACRO region(x) AS
    CASE UPPER(TRIM(x))
        WHEN 'SP' THEN 'Southeast' WHEN 'RJ' THEN 'Southeast'
        WHEN 'MG' THEN 'Southeast' WHEN 'ES' THEN 'Southeast'
        WHEN 'PR' THEN 'South'     WHEN 'SC' THEN 'South'     WHEN 'RS' THEN 'South'
        WHEN 'BA' THEN 'Northeast' WHEN 'PE' THEN 'Northeast' WHEN 'CE' THEN 'Northeast'
        WHEN 'RN' THEN 'Northeast' WHEN 'PB' THEN 'Northeast' WHEN 'MA' THEN 'Northeast'
        WHEN 'AL' THEN 'Northeast' WHEN 'SE' THEN 'Northeast' WHEN 'PI' THEN 'Northeast'
        WHEN 'DF' THEN 'Central-West' WHEN 'GO' THEN 'Central-West'
        WHEN 'MT' THEN 'Central-West' WHEN 'MS' THEN 'Central-West'
        WHEN 'AM' THEN 'North'     WHEN 'PA' THEN 'North'     WHEN 'RO' THEN 'North'
        WHEN 'TO' THEN 'North'     WHEN 'AC' THEN 'North'     WHEN 'AP' THEN 'North'
        WHEN 'RR' THEN 'North'
        ELSE 'Unknown'
    END;


-- ---------------------------------------------------------------------
-- 1. DIM_CUSTOMERS 
-- Grain: one row per customer_id (order-level ID; a returning person has several rows)
-- ---------------------------------------------------------------------

DROP TABLE IF EXISTS dim_customers;

CREATE TABLE dim_customers (
    customer_id        VARCHAR   PRIMARY KEY,
    customer_unique_id VARCHAR,
    customer_zip_code  VARCHAR,
    customer_city      VARCHAR, 
    customer_state     VARCHAR,
    customer_region    VARCHAR
);

INSERT INTO dim_customers(
    customer_id,
    customer_unique_id,
    customer_zip_code,
    customer_city,
    customer_state, 
    customer_region 
) 
SELECT 
    customer_id,
    customer_unique_id,
    customer_zip_code,
    customer_city,
    customer_state,
    region(customer_state) AS customer_region
FROM stg_customers; 

-- ---------------------------------------------------------------------
-- 2. DIM_PRODUCTS (Grain: one row per product_id)
-- ---------------------------------------------------------------------

DROP TABLE IF EXISTS dim_products;

CREATE TABLE dim_products(
    product_id                  VARCHAR PRIMARY KEY,
    product_category            VARCHAR,
    product_name_length         INTEGER, 
    product_description_length  INTEGER,
    product_photos_qty          INTEGER,
    product_weight_g            DOUBLE,
    product_length_cm           DOUBLE,
    product_height_cm           DOUBLE,
    product_width_cm            DOUBLE,
    product_volume_cm3          DOUBLE
);

INSERT INTO dim_products(
    product_id,
    product_category,
    product_name_length,
    product_description_length,
    product_photos_qty,
    product_weight_g,
    product_length_cm,
    product_height_cm,
    product_width_cm,
    product_volume_cm3
)
SELECT 
    product_id,
    product_category,
    product_name_length,
    product_description_length,
    product_photos_qty,
    product_weight_g,
    product_length_cm,
    product_height_cm,
    product_width_cm,
    (product_length_cm * product_height_cm * product_width_cm) AS product_volume_cm3
FROM stg_products; 


-- ---------------------------------------------------------------------
-- 3. DIM_SELLERS (Grain: one row per seller_id)
-- ---------------------------------------------------------------------

DROP TABLE IF EXISTS dim_sellers; 

CREATE TABLE dim_sellers(
    seller_id       VARCHAR PRIMARY KEY,
    seller_zip_code VARCHAR, 
    seller_city     VARCHAR,
    seller_state    VARCHAR,
    seller_region   VARCHAR
);

INSERT INTO dim_sellers(
    seller_id,
    seller_zip_code,
    seller_city,
    seller_state,
    seller_region
)
SELECT
    seller_id,
    seller_zip_code,
    seller_city,
    seller_state,
    region(seller_state) AS seller_region
FROM stg_sellers; 


-- ---------------------------------------------------------------------
-- 4. DIM_DATE (Grain: one row per calendar day)
-- Week start convention: Monday = 1 through Sunday = 7 (ISO-8601)
-- ---------------------------------------------------------------------

--Columns: date_key (the date itself, or an integer YYYYMMDD), full_date, year, quarter, month, month_name, year_month (like 2017-11), 
--week_of_year, day_of_week, day_name, is_weekend.

DROP TABLE IF EXISTS dim_date;

CREATE TABLE dim_date (
    date_key     INTEGER PRIMARY KEY,
    full_date    DATE,
    year         INTEGER,
    iso_year     INTEGER,
    quarter      INTEGER,
    month        INTEGER,
    month_name   VARCHAR,
    year_month   VARCHAR,
    week_of_year INTEGER,
    day_of_week  INTEGER,
    day_name     VARCHAR,
    is_weekend   BOOLEAN
);

INSERT INTO dim_date(
    date_key,
    full_date,
    year,
    iso_year,
    quarter,
    month,
    month_name,
    year_month,
    week_of_year,
    day_of_week,
    day_name,
    is_weekend
)
WITH bounds AS (
    SELECT
        DATE_TRUNC('year', MIN(order_purchase_timestamp))::DATE                                             AS start_date,
        (DATE_TRUNC('year', MAX(order_estimated_delivery_date)) + INTERVAL 1 YEAR - INTERVAL 1 DAY)::DATE   AS end_date
        FROM stg_orders
),
    calender AS(
    SELECT
        UNNEST(GENERATE_SERIES(start_date, end_date, INTERVAL 1 DAY))::DATE AS d
        FROM bounds
)
SELECT
    CAST(STRFTIME(d, '%Y%m%d') AS INTEGER) AS date_key,
    d                                      AS full_date,
    EXTRACT(YEAR FROM d)::INTEGER          AS year,
    EXTRACT(ISOYEAR FROM d):: INTEGER      AS iso_year,
    EXTRACT(QUARTER FROM d)::INTEGER       AS quarter,
    EXTRACT(MONTH FROM d)::INTEGER         AS month,
    STRFTIME(d, '%B')                      AS month_name,
    STRFTIME(d, '%Y-%m')                   AS year_month,
    EXTRACT(WEEK FROM d)::INTEGER          AS week_of_year,
    EXTRACT(ISODOW FROM d)::INTEGER        AS day_of_week,
    STRFTIME(d, '%A')                      AS day_name,
    EXTRACT(ISODOW FROM d) IN(6,7)         As is_weekend
FROM calender
ORDER BY date_key;

SELECT * FROM dim_sellers LIMIT 5;
SELECT * FROM dim_customers LIMIT 5;
SELECT * FROM dim_products LIMIT 5;
SELECT * FROM dim_date LIMIT 5;