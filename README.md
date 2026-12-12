# 🛒 Olist E-Commerce Analytics Warehouse

**An end-to-end SQL data warehouse in DuckDB: raw CSVs → staging views → star schema → analytics marts → business insights.**

![DuckDB](https://img.shields.io/badge/DuckDB-1.5.5-FFF000?logo=duckdb&logoColor=black)
![SQL](https://img.shields.io/badge/SQL-100%25-blue)
![Model](https://img.shields.io/badge/Model-Star%20Schema-orange)
![Data](https://img.shields.io/badge/Data-Olist%20(CC%20BY--NC--SA%204.0)-lightgrey)

> Built by **Sayandeep Das**, transitioning into Data & Analytics Engineering after 9 years in business operations, technical support and underwriting for US and UK enterprises. That background shows in how I work: I treat every join as a suspect, reconcile every number back to its source, and validate before I trust.

---

## 📌 Table of Contents

1. [Highlights](#-highlights)
2. [Quick Start](#-quick-start)
3. [Architecture](#-architecture)
4. [Data Model](#-data-model)
5. [Business Rules and Definitions](#-business-rules-and-definitions)
6. [Data Quality and Validation](#-data-quality-and-validation)
7. [Business Questions and Results](#-business-questions-and-results)
8. [Challenges and What I Learned](#-challenges-and-what-i-learned)
9. [Design Decisions](#-design-decisions)
10. [Limitations and Next Steps](#-limitations-and-next-steps)
11. [Repository Structure](#-repository-structure)
12. [Dataset and Licence](#-dataset-and-licence)
13. [Contact](#-contact)

---

## ✨ Highlights

**Engineering**
- 🧱 **Layered pipeline** in pure SQL: 7 staging views → 4 dimensions + 1 fact → 2 analytics marts, orchestrated by one master script.
- ⭐ **Star schema** with explicit grain per table, and `CREATE TABLE` + `INSERT INTO ... SELECT` for dims and facts so the schema is deliberate and typed.
- ✅ **Validation suite** with row and money parity, key uniqueness, orphan checks, grain checks and mart-to-fact reconciliation.
- 🔁 **Idempotent, reproducible run**: a clean build from an empty database completes end to end with one command.
- 🧯 **Fan-out control**: order-level attributes are collapsed to the correct grain *before* aggregation, so revenue is never double-counted.

**Findings** (from the 5 business questions)
- 📈 Monthly revenue grew from **R$120K (Jan 2017)** to a **R$1.00M peak (Nov 2017)**, then plateaued around R$850K to R$990K in 2018.
- 🚚 **Late deliveries cost reviews**: average score **4.29 on time vs 2.57 late**, and 1-star reviews jump from **6.6% to 46.2%**.
- 🔁 Only **3.04%** of customers ever buy twice, so repeat purchasing is the largest growth gap.
- 🧮 **17 of 74 categories** generate ~80% of revenue.
- ⚠️ **At Risk sellers are 15% of sellers but 19.8% of revenue**, so the risk is commercially material.

---

## 🚀 Quick Start

### 1. Prerequisites
- [DuckDB CLI](https://duckdb.org/docs/installation/) (built and tested on **v1.5.5**)
- Git, and a free Kaggle account to download the data

```bash
# DuckDB on Linux / WSL
curl https://install.duckdb.org | sh
```

### 2. Clone the repository
```bash
git clone https://github.com/sayandeep-das/olist_ecommerce_analytics.git
cd olist_ecommerce_analytics
```

### 3. Download the dataset
The data is **not** stored in this repo (licence and size). Download the
[Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) from Kaggle (free login required), then either:

- **Browser:** download the ZIP, unzip it, and copy the CSVs into `raw_dataset/`
- **Kaggle CLI:**
  ```bash
  kaggle datasets download -d olistbr/brazilian-ecommerce -p raw_dataset --unzip
  ```

The pipeline reads these **8 files** (the download also contains `olist_geolocation_dataset.csv`, which is deliberately unused):

```
raw_dataset/
├── olist_customers_dataset.csv
├── olist_orders_dataset.csv
├── olist_order_items_dataset.csv
├── olist_order_payments_dataset.csv
├── olist_order_reviews_dataset.csv
├── olist_products_dataset.csv
├── olist_sellers_dataset.csv
└── product_category_name_translation.csv
```

### 4. Run the full pipeline
Run from the **project root**, because the scripts use relative paths:

```bash
duckdb warehouse/olist.duckdb < sql_scripts/00_run_pipeline.sql
```

This builds staging → star schema → marts, runs all validation checks, then answers the 5 business questions. The `.duckdb` file is created in `warehouse/`. To start clean, delete it first:

```bash
rm -f warehouse/olist.duckdb
```

### 5. Explore the results
```bash
duckdb warehouse/olist.duckdb
```
```sql
SELECT * FROM mart_seller_logistics_scorecard ORDER BY orders DESC LIMIT 10;
```

---

## 🏗️ Architecture

```mermaid
flowchart TB
    RAW["1. RAW SOURCES<br/>8 Olist CSV files<br/>orders · order_items<br/>customers · products<br/>sellers · payments<br/>reviews · category names"]

    subgraph STAGING["2. STAGING: DuckDB views over the CSVs"]
        direction LR
        MAC["Macros<br/>initcap · parse_ts · region"]
        STG["7 stg_ views<br/>trim · type · parse dates · standardise text"]
        MAC --> STG
    end

    subgraph WH["3. STAR SCHEMA: tables"]
        direction TB
        DC["dim_customers<br/>1 row per customer_id"]
        DP["dim_products"]
        DS["dim_sellers<br/>+ region"]
        DD["dim_date"]
        FACT["FACT_ORDER_ITEMS<br/>1 row per order item"]
        DC --> FACT
        DP --> FACT
        DS --> FACT
        DD --> FACT
    end

    subgraph MARTS["4. ANALYTICS MARTS: CTAS"]
        direction TB
        M1["mart_sales_monthly_category<br/>month x category"]
        M2["mart_seller_logistics_scorecard<br/>1 row per seller"]
    end

    subgraph OUT["5. VALIDATION AND INSIGHTS"]
        direction TB
        VAL["Validation checks<br/>row parity · keys · orphans · revenue ties"]
        BQ["Business questions<br/>5 questions, Q1 to Q5<br/>growth · delivery vs reviews<br/>RFM · category Pareto<br/>seller scorecard"]
    end

    RAW ==> STAGING ==> WH ==> MARTS ==> OUT

    style STAGING fill:#f4f8f5,stroke:#4a9a6b,stroke-width:3px
    style WH fill:#f3f8fd,stroke:#3a86c8,stroke-width:3px
    style MARTS fill:#f6f3fc,stroke:#7a5bc0,stroke-width:3px
    style OUT fill:#fdf3f3,stroke:#c25b5b,stroke-width:3px

    classDef raw fill:#cfdcf1,stroke:#2f5597,stroke-width:3px,color:#0b1c36,font-weight:bold
    classDef stg fill:#cdebd9,stroke:#2e8555,stroke-width:3px,color:#0a2a18,font-weight:bold
    classDef dim fill:#cbe4f7,stroke:#2377b8,stroke-width:3px,color:#082540,font-weight:bold
    classDef fact fill:#ffd966,stroke:#b07d00,stroke-width:5px,color:#2e2000,font-weight:bold
    classDef mart fill:#dccdf5,stroke:#5a3fa8,stroke-width:4px,color:#1d1040,font-weight:bold
    classDef out fill:#f8cccc,stroke:#b03a3a,stroke-width:3px,color:#3d0c0c,font-weight:bold
    class RAW raw
    class MAC,STG stg
    class DC,DP,DS,DD dim
    class FACT fact
    class M1,M2 mart
    class VAL,BQ out
```

| Layer | Object type | Script | Purpose |
|---|---|---|---|
| Staging | Views | [`01_staging.sql`](sql_scripts/01_staging.sql) | Clean, type and standardise raw CSVs without copying data |
| Core | Tables | [`02_build_schema.sql`](sql_scripts/02_build_schema.sql) | Star schema: 4 dimensions + 1 fact |
| Marts | Tables (CTAS) | [`03_analytics_marts.sql`](sql_scripts/03_analytics_marts.sql) | Pre-aggregated, business-ready datasets |
| Validation | Queries | [`04_validation.sql`](sql_scripts/04_validation.sql) | Data quality and reconciliation checks |
| Insights | Queries | [`05_business_questions.sql`](sql_scripts/05_business_questions.sql) | Five business questions answered in SQL |
| Orchestration | Master script | [`00_run_pipeline.sql`](sql_scripts/00_run_pipeline.sql) | Runs all of the above in order |

---

## 🧩 Data Model

### Source schema (raw Olist)

<img src="docs/erd_diagram.png" alt="Olist source ERD" width="720">

> The source has 9 tables. `geolocation` is intentionally not modelled: it is keyed by zip prefix with many rows per prefix, adds fan-out risk, and none of the five business questions need coordinates.

### Star schema (this project)

```mermaid
erDiagram
    DIM_CUSTOMERS ||--o{ FACT_ORDER_ITEMS : customer_id
    DIM_PRODUCTS  ||--o{ FACT_ORDER_ITEMS : product_id
    DIM_SELLERS   ||--o{ FACT_ORDER_ITEMS : seller_id
    DIM_DATE      ||--o{ FACT_ORDER_ITEMS : purchase_date_key

    FACT_ORDER_ITEMS {
        string order_id PK
        int order_item_id PK
        string customer_id FK
        string product_id FK
        string seller_id FK
        int purchase_date_key FK
        decimal price
        decimal freight_value
        decimal item_total
        string order_status
        boolean is_late_delivery
        boolean is_late_shipment
        int delivery_days
        int review_score
    }
    DIM_CUSTOMERS {
        string customer_id PK
        string customer_unique_id
        string customer_city
        string customer_state
        string customer_region
    }
    DIM_PRODUCTS {
        string product_id PK
        string product_category
        double product_weight_g
        double product_volume_cm3
    }
    DIM_SELLERS {
        string seller_id PK
        string seller_city
        string seller_state
        string seller_region
    }
    DIM_DATE {
        int date_key PK
        date full_date
        int year
        int iso_year
        string year_month
        boolean is_weekend
    }
```

### Tables and grain

Click a table name to jump to its SQL.

| Table | Type | Grain | Rows |
|---|---|---|---:|
| [`dim_customers`](sql_scripts/02_build_schema.sql#L37) | Dimension | One row per `customer_id` (order-level ID; a returning person has several rows) | 99,441 |
| [`dim_products`](sql_scripts/02_build_schema.sql#L69) | Dimension | One row per `product_id` | 32,951 |
| [`dim_sellers`](sql_scripts/02_build_schema.sql#L114) | Dimension | One row per `seller_id` (with `region` macro) | 3,095 |
| [`dim_date`](sql_scripts/02_build_schema.sql#L148) | Dimension | One row per calendar day (ISO-8601, Monday = 1 to Sunday = 7) | 1,096 |
| [`fact_order_items`](sql_scripts/02_build_schema.sql#L212) | Fact | One row per order line item (`order_id` + `order_item_id`) | 112,650 |
| [`mart_sales_monthly_category`](sql_scripts/03_analytics_marts.sql#L19) | Mart | One row per (`year_month`, `product_category`) | 1,282 |
| [`mart_seller_logistics_scorecard`](sql_scripts/03_analytics_marts.sql#L58) | Mart | One row per `seller_id` | 3,053 |

### Staging views

| View | Source file | Key cleaning | SQL |
|---|---|---|---|
| `stg_customers` | customers | Trim, zero-pad zip to 5 chars, title-case city, upper-case state | [L43](sql_scripts/01_staging.sql#L43) |
| `stg_orders` | orders | Parse 5 timestamp columns with `parse_ts` macro, lower-case status | [L55](sql_scripts/01_staging.sql#L55) |
| `stg_order_items` | order_items | Money as `DECIMAL(12,2)`, drop negative price or freight | [L71](sql_scripts/01_staging.sql#L71) |
| `stg_products` | products + translation | English → Portuguese → `'Unknown'` category fallback; fix source column typo | [L91](sql_scripts/01_staging.sql#L91) |
| `stg_sellers` | sellers | Trim and standardise text | [L114](sql_scripts/01_staging.sql#L114) |
| `stg_order_payments` | order_payments | Money as `DECIMAL(12,2)`, drop negative values | [L126](sql_scripts/01_staging.sql#L126) |
| `stg_order_reviews` | order_reviews | Empty comments to `NULL`, parse dates | [L142](sql_scripts/01_staging.sql#L142) |

Reusable macros: [`initcap`](sql_scripts/01_staging.sql#L15) and [`parse_ts`](sql_scripts/01_staging.sql#L33) (staging), [`region`](sql_scripts/02_build_schema.sql#L13) (state → Brazilian region).

---

## 📏 Business Rules and Definitions

| Concept | Definition |
|---|---|
| **Revenue** | `SUM(price)` of order items. Freight is tracked separately and excluded |
| **Excluded orders** | `canceled` and `unavailable` are excluded from marts and business questions, so figures reflect realised demand |
| **Late shipment** | `order_delivered_carrier_date > shipping_limit_date`: did the *seller* hand over on time? (attributable to the seller) |
| **Late delivery** | `order_delivered_customer_date > order_estimated_delivery_date`, compared at date level: did the *customer* get it on time? (also influenced by carrier and geography) |
| **Delivery days** | Purchase date to delivered-to-customer date |
| **Review score** | Latest review per order. Olist reviews are not unique per order |
| **Review attribution** | In multi-seller orders, the order's review is attributed once to each participating seller |
| **Customer** | `customer_unique_id` identifies a real person. `customer_id` is generated per order |
| **Seller tiers** | **Low Volume** (< 5 orders) · **Top Performer** (avg review ≥ 4.2 and late shipments ≤ 5%) · **At Risk** (avg review < 3.5 or late shipments > 15%) · **Standard** (everyone else) |
| **Customer segments** | **One-time** (1 order) · **Repeat** (2 orders) · **Loyal** (3+ orders) |
| **Partial months** | Sep 2016, Oct 2016, Dec 2016 and Sep 2018 are excluded from the growth analysis because they have almost no data |

---

## ✅ Data Quality and Validation

[`04_validation.sql`](sql_scripts/04_validation.sql) runs after every build. Each check states its expected result inline.

| Area | Checks | SQL |
|---|---|---|
| Staging → dims | Row-count parity, primary-key uniqueness, region macro returns no `Unknown` | [L35](sql_scripts/04_validation.sql#L35) |
| `dim_date` | Zero gaps across 1,096 days, ISO-week boundary behaviour (`year` vs `iso_year`) | [L105](sql_scripts/04_validation.sql#L105) |
| `fact_order_items` | Row parity, money parity, orphan keys, NULLs, value sanity, date-key match, derived flags, one review per order | [L127](sql_scripts/04_validation.sql#L127) |
| Mart 1 | Revenue and items tie to the fact, no duplicate grain rows | [L230](sql_scripts/04_validation.sql#L230) |
| Mart 2 | One row per seller, revenue ties to the fact, percentages in range | [L257](sql_scripts/04_validation.sql#L257) |

### Data quality findings (documented, not hidden)

| Finding | Count | Handling |
|---|---:|---|
| Products with no English or Portuguese category | 610 | Labelled `Unknown`, kept |
| Products with missing weight | 2 | Left `NULL`, not imputed |
| Fact rows with no delivery date (orders not delivered) | 2,965 | Kept; delivery metrics are `NULL`; excluded from delivery analysis |
| Fact rows with no review | 768 | Kept; `review_score` is `NULL` |
| Sellers excluded from the scorecard | 42 | Sellers whose orders are all canceled or unavailable |
| Seller cities with messy values (slashes, digits, hyphens, e.g. `Sbc/sp`) | 608 | Documented; not cleaned, as no question depends on seller city |
| Source column typo (`product_name_lenght`) | 2 columns | Read as spelled in the CSV, renamed in staging |

---

## 📊 Business Questions and Results

All five questions live in [`05_business_questions.sql`](sql_scripts/05_business_questions.sql). Outputs below come from a clean run.

### Q1. How is revenue growing month over month? ([SQL](sql_scripts/05_business_questions.sql#L12))
Monthly revenue with MoM growth, running total and a 3-month moving average, from `mart_sales_monthly_category`.

<img src="docs/images/monthly_revenue.png" alt="Monthly revenue chart" width="760">

| Month | Revenue (R$) | MoM % | Running total (R$) | 3-mo avg (R$) |
|---|---:|---:|---:|---:|
| 2017-01 | 120,098.27 | – | 120,098.27 | 120,098.27 |
| 2017-06 | 429,916.61 | -14.56 | 2,020,317.72 | 428,972.93 |
| 2017-11 | 1,003,862.14 | +52.06 | 5,366,308.48 | 761,819.22 |
| 2018-03 | 981,051.06 | +17.09 | 8,872,895.05 | 921,467.59 |
| 2018-08 | 848,860.10 | -3.32 | 13,449,529.68 | 863,389.97 |

**Finding:** revenue grew about 8x in ten months to the November 2017 peak (the Black Friday month), then plateaued at R$850K to R$990K a month. The 3-month average peaks in May 2018 and softens afterwards, so the growth story is early-stage expansion followed by a flat 2018.

<details>
<summary>Full monthly table (20 months)</summary>

| Month | Revenue (R$) | MoM % | 3-mo avg (R$) |
|---|---:|---:|---:|
| 2017-01 | 120,098.27 | – | 120,098.27 |
| 2017-02 | 244,959.35 | 103.97 | 182,528.81 |
| 2017-03 | 368,341.32 | 50.37 | 244,466.31 |
| 2017-04 | 353,842.98 | -3.94 | 322,381.22 |
| 2017-05 | 503,159.19 | 42.20 | 408,447.83 |
| 2017-06 | 429,916.61 | -14.56 | 428,972.93 |
| 2017-07 | 492,287.30 | 14.51 | 475,121.03 |
| 2017-08 | 568,245.79 | 15.43 | 496,816.57 |
| 2017-09 | 621,415.91 | 9.36 | 560,649.67 |
| 2017-10 | 660,179.62 | 6.24 | 616,613.77 |
| 2017-11 | 1,003,862.14 | 52.06 | 761,819.22 |
| 2017-12 | 742,183.79 | -26.07 | 802,075.18 |
| 2018-01 | 945,456.29 | 27.39 | 897,167.41 |
| 2018-02 | 837,895.43 | -11.38 | 841,845.17 |
| 2018-03 | 981,051.06 | 17.09 | 921,467.59 |
| 2018-04 | 993,592.98 | 1.28 | 937,513.16 |
| 2018-05 | 992,871.75 | -0.07 | 989,171.93 |
| 2018-06 | 863,265.53 | -13.05 | 949,910.09 |
| 2018-07 | 878,044.27 | 1.71 | 911,393.85 |
| 2018-08 | 848,860.10 | -3.32 | 863,389.97 |

</details>

### Q2. How well do we deliver, and does lateness hurt reviews? ([SQL](sql_scripts/05_business_questions.sql#L47))
Delivered orders only, collapsed to **one row per order** because the fact repeats order fields on every item.

| Delivery status | Orders | % of orders | Late-shipment % | Avg review | 1-star % | 5-star % |
|---|---:|---:|---:|---:|---:|---:|
| On-time | 88,644 | 91.89 | 7.44 | **4.29** | 6.59 | 62.43 |
| Late | 7,826 | 8.11 | 27.19 | **2.57** | 46.22 | 22.24 |

**Finding:** 8% of orders arrive late, and they score **1.7 points lower** on average. Nearly half of late orders get a 1-star review, against 6.6% of on-time ones. Late orders are also 3.7x more likely to have been shipped late by the seller, so a large share of lateness starts with the seller handover.

### Q3. Who are our best customers, and how many come back? ([SQL](sql_scripts/05_business_questions.sql#L83))
Customers are identified by `customer_unique_id`.

| Segment | Customers | % of customers | Orders | Revenue (R$) | % of revenue | Avg revenue per customer (R$) |
|---|---:|---:|---:|---:|---:|---:|
| One-time | 92,096 | 96.96 | 92,096 | 12,743,932.31 | 94.44 | 138.38 |
| Repeat (2 orders) | 2,651 | 2.79 | 5,302 | 650,963.95 | 4.82 | 245.55 |
| Loyal (3+ orders) | 236 | 0.25 | 801 | 99,504.48 | 0.74 | 421.63 |

**Finding:** the repeat-purchase rate is only **3.04%** (2,887 of 94,983 customers). Repeat and loyal customers spend 1.8x and 3.0x as much as one-time buyers, which is the clearest retention opportunity in the data.

### Q4. Which product categories matter most, and how concentrated is revenue? ([SQL](sql_scripts/05_business_questions.sql#L119))
Pareto analysis of revenue share and cumulative share by category.

| Rank | Category | Orders | Avg item price (R$) | Revenue share % | Cumulative % | Tier |
|---:|---|---:|---:|---:|---:|---|
| 1 | Health Beauty | 8,800 | 130.34 | 9.31 | 9.31 | A - Core |
| 2 | Watches Gifts | 5,604 | 200.70 | 8.88 | 18.18 | A - Core |
| 3 | Bed Bath Table | 9,399 | 93.36 | 7.68 | 25.86 | A - Core |
| 4 | Sports Leisure | 7,673 | 114.06 | 7.26 | 33.12 | A - Core |
| 5 | Computers Accessories | 6,654 | 116.22 | 6.70 | 39.82 | A - Core |
| … | … | … | … | … | … | … |
| 17 | Computers | 181 | 1,098.34 | 1.65 | 79.68 | A - Core |
| 18 | Pet Shop | 1,706 | 110.08 | 1.58 | 81.26 | B - Mid-Tail |

**Finding:** **17 of 74 categories (23%) generate ~80% of revenue.** The top 5 alone account for 39.8%. Note the contrast between *Watches Gifts* (rank 2 on just 5,604 orders at R$200 per item) and *Bed Bath Table* (most orders, lower price per item): revenue rank and order rank tell different stories.

### Q5. Which sellers are strong, and which are a risk? ([SQL](sql_scripts/05_business_questions.sql#L167))
Built on `mart_seller_logistics_scorecard`.

| Tier | Sellers | % of sellers | % of revenue | Avg review | Late shipment % | Late delivery % |
|---|---:|---:|---:|---:|---:|---:|
| Top Performer | 579 | 18.96 | 24.02 | 4.51 | 0.64 | 4.32 |
| Standard | 742 | 24.30 | 52.14 | 4.08 | 5.78 | 7.88 |
| Low Volume | 1,270 | 41.60 | 4.09 | 3.94 | 14.92 | 8.91 |
| At Risk | 462 | 15.13 | 19.75 | 3.75 | 28.74 | 13.17 |

**Finding:** **At Risk sellers are 15% of the base but 19.8% of revenue**, shipping late 28.7% of the time against 0.6% for Top Performers. The query also produces an actionable **top-10 watchlist** for both strong and at-risk sellers. Because the risk tier is revenue-material, fixing handover performance there is worth more than any change to the long tail of low-volume sellers.

---

## 🧠 Challenges and What I Learned

### The hard part: managing grain and avoiding fan-out
Almost every bug I hit in this project was a **grain** problem, so this is where I learned the most.

**The problem.** `fact_order_items` is one row per order *item*. But orders also carry order-level attributes (review score, delivery dates, status), and orders can have multiple items, payments, reviews and sellers. Join or aggregate carelessly and the order-level values repeat once per item, which silently multiplies revenue, review averages and late-delivery counts (a Cartesian fan-out).

**How I handled it**
- **Collapse before you aggregate.** In Q2, I reduce the fact to one row per delivered order in a CTE before computing delivery and review metrics. In `mart_seller_logistics_scorecard`, step 1 collapses to one row per *seller + order* using `BOOL_OR` flags, and only step 2 aggregates to one row per seller.
- **One review per order.** Reviews are not unique per order, so the fact keeps the latest review using `QUALIFY ROW_NUMBER() OVER (...) = 1`, and validation asserts exactly one score per order.
- **Reconcile instead of trusting.** Every layer is checked against the one before it: staging row counts against dimensions, money against staging, and both marts back to the fact.

### Bugs that validation caught
| Bug | How it surfaced | Lesson |
|---|---|---|
| Mart revenue showed R$112K against R$13.49M in the fact | Reconciliation check | I had used `COUNT(price)` instead of `SUM(price)`. Always tie aggregates back to the source |
| Seller scorecard returned duplicate sellers | One-row-per-seller grain check | A per-order column in `GROUP BY` broke the grain |
| Running total *decreased* between months | Eyeballing the monotonic series, then tying the end total to the fact | A window ordered by revenue instead of month. Window `ORDER BY` defines the meaning of "previous" |
| Wrong delivery days and lateness | Derived-flag checks | Wrong date column, and a timestamp compared to a date |

### Other lessons
- **Real data is messy.** Mixed timestamp formats led to a `parse_ts` macro; a typo in the source column names (`lenght`) had to be handled explicitly; `customer_id` is per order, so person-level analysis needs `customer_unique_id`.
- **Decide grain first, then write SQL.** Writing the grain of every table into the schema comments made reviewing joins much faster.
- **State definitions.** "Late" can mean late shipment (seller) or late delivery (carrier, geography). Separating them made the seller scorecard fair.
- **Validate the story, not just the syntax.** Several wrong results ran without errors. A query that runs is not a query that is right.

---

## 🧭 Design Decisions

- **Staging as views, core as tables, marts as CTAS.** Views keep staging cheap and always in sync with the CSVs. Dims and facts use explicit `CREATE TABLE` + `INSERT INTO ... SELECT` for typed, deliberate schemas, and marts use `CREATE OR REPLACE TABLE ... AS SELECT` because they are fully derived and rebuilt each run.
- **No foreign-key constraints.** Referential integrity is verified by orphan checks in the validation suite, which keeps bulk loads simple and makes failures observable and reportable.
- **One fact table, not two.** Reviews and payments are order-level facts at a different grain. Rather than force them into the item grain, reviews are folded in as the latest score per order, and payments are left for a future `fact_payments` (see below).
- **Two marts with distinct grains.** One for time and category analysis, one for seller operations, so each business question reads a small, pre-aggregated table.
- **DuckDB.** Zero-setup, columnar, fast on a laptop, and has the SQL features this project needed (`QUALIFY`, `FILTER`, `BOOL_OR`, window functions, `try_strptime`).
- **Scope.** Deliberately SQL-only for a focused first project. No BI layer, so the work stays on modelling and reliability.

---

## 🔭 Limitations and Next Steps

### Known limitations
- Payments are not modelled as a fact, so revenue is item-price based and is not reconciled to `payment_value`.
- Validation prints results and relies on me to read them; it does not yet fail the run automatically.
- The pipeline is a full rebuild each run, with no incremental loading.
- `dim_customers` has one row per `customer_id`; a person-level dimension on `customer_unique_id` would be cleaner.
- Natural keys are used instead of surrogate keys, which is fine at this scale.
- Messy seller city values (608) are documented but not cleaned.

### Roadmap
1. **Harden this project:** turn validation into assertions that stop the run (e.g. with DuckDB's `error()`), run them in **GitHub Actions** on every push, and add a `fact_payments` table.
2. **Project 2: ingestion + dbt.** Ingest the same dataset with **Python** into Parquet (schema checks, logging, idempotent re-runs), then rebuild the models in **dbt** (`dbt-duckdb`) with tests, docs and lineage. Port the same models to **Snowflake** via the dbt adapter.
3. **Project 3: cloud lakehouse.** ADLS Gen2 + Databricks with Delta in a bronze / silver / gold layout, orchestrated with Azure Data Factory.

---

## 📁 Repository Structure

```
olist_ecommerce_analytics/
├── README.md
├── .gitignore
├── docs/
│   ├── erd_diagram.png            # source schema ERD
│   └── images/
│       └── monthly_revenue.png    # Q1 chart
├── sql_scripts/
│   ├── 00_run_pipeline.sql        # master script: runs 01 → 05
│   ├── 01_staging.sql             # macros + 7 staging views
│   ├── 02_build_schema.sql        # 4 dimensions + 1 fact
│   ├── 03_analytics_marts.sql     # 2 marts (CTAS)
│   ├── 04_validation.sql          # data quality and reconciliation
│   └── 05_business_questions.sql  # Q1 to Q5
├── raw_dataset/                   # put the Kaggle CSVs here (git-ignored)
├── warehouse/                     # DuckDB file is created here (git-ignored)
└── exports/                       # optional local outputs (git-ignored)
```

---

## 📜 Dataset and Licence

This project uses the **[Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)**, released by Olist under **[CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)**. The data is **not** redistributed in this repository. Please download it from Kaggle and respect the licence (attribution, non-commercial use, share-alike).

The SQL code and documentation in this repository are released under the [MIT License](LICENSE). The dataset keeps its own CC BY-NC-SA 4.0 licence.

---

## 📬 Contact

**Sayandeep Das**: aspiring Data / Analytics Engineer (SQL · DuckDB · data modelling · pipeline reliability)

- 💼 LinkedIn: [linkedin.com/in/sayandeep-das-060102240](https://www.linkedin.com/in/sayandeep-das-060102240)
- 🐙 GitHub: [@sayandeep-das](https://github.com/sayandeep-das)

Thanks for taking the time to explore this project. I enjoy turning messy source data into models people can trust, and I'm always keen to learn from other data engineers and analysts. If you'd like to talk shop or share feedback, you can find me on LinkedIn.

**Next up is a Python ingestion and dbt version of this pipeline, so there is more to come.**
