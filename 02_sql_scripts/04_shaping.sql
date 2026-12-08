-- 04_shaping.sql : build the physical analysis tables from the cleaning views.
-- Safe to re-run: every table is dropped and rebuilt. The raw table is untouched.

-- 1) Sales lines without exact duplicates (DISTINCT removes lines identical in every column)
DROP TABLE IF EXISTS fact_sales_lines;
CREATE TABLE fact_sales_lines AS
SELECT DISTINCT
    invoice, stockcode, description, quantity, invoicedate, invoice_date,
    invoice_month, price, customer_id, country, line_value, has_customer, is_product
FROM vw_sales_lines;

ALTER TABLE fact_sales_lines
    ADD INDEX idx_invoice (invoice),
    ADD INDEX idx_customer (customer_id),
    ADD INDEX idx_stockcode (stockcode),
    ADD INDEX idx_month (invoice_month),
    ADD INDEX idx_country (country);

-- 2) One row per invoice (an order). invoice_datetime = earliest line time,
--    because 83 invoices carry more than one timestamp.
DROP TABLE IF EXISTS fact_invoices;
CREATE TABLE fact_invoices AS
SELECT
    invoice,
    MIN(invoicedate)                                      AS invoice_datetime,
    MIN(invoice_date)                                     AS invoice_date,
    MIN(invoice_month)                                    AS invoice_month,
    MAX(customer_id)                                      AS customer_id,   -- one customer per invoice (verified)
    MAX(country)                                          AS country,
    COUNT(*)                                              AS line_count,
    SUM(quantity)                                         AS units,
    SUM(line_value)                                       AS revenue_all,
    SUM(CASE WHEN is_product = 1 THEN line_value ELSE 0 END) AS revenue_products
FROM fact_sales_lines
GROUP BY invoice;

ALTER TABLE fact_invoices
    ADD PRIMARY KEY (invoice),
    ADD INDEX idx_customer (customer_id),
    ADD INDEX idx_month (invoice_month),
    ADD INDEX idx_country (country);

-- 3) One row per known customer (customers with no id are excluded here by design)
DROP TABLE IF EXISTS dim_customers;
CREATE TABLE dim_customers AS
SELECT
    customer_id,
    MIN(invoice_date)       AS first_order_date,
    MAX(invoice_date)       AS last_order_date,
    COUNT(*)                AS orders,
    SUM(units)              AS units,
    SUM(revenue_all)        AS revenue_all,
    SUM(revenue_products)   AS revenue_products,
    MAX(country)            AS country
FROM fact_invoices
WHERE customer_id IS NOT NULL
GROUP BY customer_id;

ALTER TABLE dim_customers ADD PRIMARY KEY (customer_id);

-- ---------- Checks ----------

-- A) Row counts of the new tables
SELECT 'fact_sales_lines' AS tbl, COUNT(*) AS row_count FROM fact_sales_lines
UNION ALL SELECT 'fact_invoices',  COUNT(*) FROM fact_invoices
UNION ALL SELECT 'dim_customers',  COUNT(*) FROM dim_customers;

-- B) Effect of removing duplicates (before = view, after = table)
SELECT
    (SELECT COUNT(*) FROM vw_sales_lines)                  AS lines_before,
    (SELECT COUNT(*) FROM fact_sales_lines)                AS lines_after,
    (SELECT ROUND(SUM(line_value), 2) FROM vw_sales_lines) AS revenue_before,
    (SELECT ROUND(SUM(line_value), 2) FROM fact_sales_lines) AS revenue_after;

-- C) Consistency: invoice table must equal the line table in revenue and units
SELECT
    ROUND((SELECT SUM(line_value) FROM fact_sales_lines) - (SELECT SUM(revenue_all) FROM fact_invoices), 2) AS revenue_diff,
    (SELECT SUM(quantity) FROM fact_sales_lines) - (SELECT SUM(units) FROM fact_invoices)                    AS units_diff;

-- D) Customers: share of revenue that has no customer id
SELECT
    ROUND(SUM(CASE WHEN customer_id IS NULL THEN revenue_all END), 2) AS revenue_no_customer,
    ROUND(SUM(revenue_all), 2)                                        AS revenue_total,
    ROUND(100 * SUM(CASE WHEN customer_id IS NULL THEN revenue_all END) / SUM(revenue_all), 1) AS pct_no_customer
FROM fact_invoices;