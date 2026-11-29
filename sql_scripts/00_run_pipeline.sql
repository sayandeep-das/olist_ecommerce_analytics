-- =====================================================================
-- MASTER PIPELINE SCRIPT: Olist E-Commerce Data Warehouse
-- Executes Staging -> Core Star Schema -> Data Quality Validation
-- Run from project root: duckdb data/olist.duckdb < sql_scripts/00_run_pipeline.sql
-- =====================================================================

.echo on
.timer on

-- Step 1: Build Staging Views & Helper Macros
.read sql_scripts/01_staging.sql

-- Step 2: Build Core Star Schema (Dimensions first, then Fact Table)
.read sql_scripts/02_build_schema.sql

-- Step 3: Run End-to-End Data Quality & Referential Integrity Checks
.read sql_scripts/03_validation.sql