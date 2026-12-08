-- 01_explore.sql : first look at the imported data and verification of the import.
-- Table: raw_online_retail
-- Columns (as created by 01_connect_and_load.py): invoice, stockcode, description, quantity, invoicedate, price, customer_id, country

-- 1) Column names and types as MySQL stored them
SHOW COLUMNS FROM raw_online_retail;

-- 2) Row count (expected: 1,067,371)
SELECT COUNT(*) AS total_rows FROM raw_online_retail;

-- 3) Sample rows
SELECT * FROM raw_online_retail LIMIT 10;

-- 4) Date range (expected: 2009-12-01 .. 2011-12-09)
SELECT MIN(InvoiceDate) AS first_date, MAX(InvoiceDate) AS last_date
FROM raw_online_retail;

-- 5) Missing customer id: must be NULL, never 0
SELECT
    SUM(customer_id IS NULL) AS customer_null,
    SUM(customer_id = 0)     AS customer_zero,
    COUNT(*)                 AS total_rows
FROM raw_online_retail;

-- 6) Missing description
SELECT
    SUM(Description IS NULL)                  AS description_null,
    SUM(TRIM(COALESCE(Description,'')) = '')  AS description_blank
FROM raw_online_retail;

-- 7) Special rows that must be understood before cleaning
SELECT
    SUM(Invoice LIKE 'C%')  AS cancellation_lines,
    SUM(Quantity < 0)       AS negative_quantity_lines,
    SUM(Price = 0)          AS zero_price_lines,
    SUM(Price < 0)          AS negative_price_lines
FROM raw_online_retail;

-- 8) Distinct counts
SELECT
    COUNT(DISTINCT Invoice)       AS invoices,
    COUNT(DISTINCT StockCode)     AS products,
    COUNT(DISTINCT customer_id) AS customers,
    COUNT(DISTINCT Country)       AS countries
FROM raw_online_retail;
