-- =====================================================================
-- MASTER PIPELINE SCRIPT: Olist E-Commerce Data Warehouse
-- Executes Staging -> Core Star Schema -> Data Quality Validation
-- Run from project root: duckdb warehouse/olist_warehouse.duckdb < sql_scripts/00_run_pipeline.sql
-- =====================================================================

.echo on
.timer on
.bail on

-- Step 1: Build Staging Views & Helper Macros
.read sql_scripts/01_staging.sql

-- Step 2: Build Core Star Schema (Dimensions first, then Fact Table)
.read sql_scripts/02_build_schema.sql

-- Step 3: Build Two Analytics Marts: mart_sales_monthly_category & mart_seller_logistics_scorecard
.read sql_scripts/03_analytics_marts.sql

-- Step 4: Run End-to-End Data Quality & Referential Integrity Checks
.read sql_scripts/04_validation.sql

-- Step 5: Answer 5 Business Questions Based Upon Analytics_marts and Fact and Dim Tables
.read sql_scripts/05_business_questions.sql