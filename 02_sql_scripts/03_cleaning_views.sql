-- 03_cleaning_views.sql : cleaning by VIEWS only. The raw table is never modified.
-- Every raw line lands in exactly ONE of: sales / cancellations / excluded.
-- Rules come from 02_profiling results (see README decisions).

-- 1) Classify every line (no row is dropped here)
CREATE OR REPLACE VIEW vw_lines_classified AS
SELECT
    invoice,
    UPPER(TRIM(stockcode))                                   AS stockcode,
    NULLIF(TRIM(description), '')                            AS description,
    quantity,
    invoicedate,
    DATE(invoicedate)                                        AS invoice_date,
    DATE_SUB(DATE(invoicedate), INTERVAL DAYOFMONTH(invoicedate) - 1 DAY) AS invoice_month,
    price,
    customer_id,                                             -- stays NULL when unknown, never 0
    CASE country
        WHEN 'EIRE' THEN 'Ireland'
        WHEN 'RSA'  THEN 'South Africa'
        WHEN 'USA'  THEN 'United States'
        ELSE country
    END                                                      AS country,
    quantity * price                                         AS line_value,
    CASE
        WHEN invoice REGEXP '^[0-9]+$' THEN 'sale'
        WHEN invoice LIKE 'C%'         THEN 'cancellation'
        ELSE 'adjustment'                                    -- e.g. A-invoices (bad debt)
    END                                                      AS invoice_type,
    (customer_id IS NOT NULL)                                AS has_customer,
    (UPPER(TRIM(stockcode)) REGEXP '^[0-9]{5}')              AS is_product,
    CASE
        -- Verified in the data: two huge orders cancelled 12-16 minutes later by the same customer
        -- (541431/C541433 on 2011-01-18, 581483/C581484 on 2011-12-09). They never were real sales.
        WHEN invoice IN ('541431', 'C541433', '581483', 'C581484')
             AND UPPER(TRIM(stockcode)) IN ('23166', '23843')        THEN 'order_cancelled_within_minutes'
        WHEN invoice NOT REGEXP '^[0-9]+$' AND invoice NOT LIKE 'C%' THEN 'adjustment_invoice'
        WHEN price < 0                                               THEN 'negative_price'
        WHEN price = 0                                               THEN 'zero_price'
        WHEN quantity = 0                                            THEN 'zero_quantity'
        WHEN invoice LIKE 'C%' AND quantity > 0                      THEN 'cancellation_positive_qty'
        WHEN invoice NOT LIKE 'C%' AND quantity < 0                  THEN 'negative_qty_on_sale'
        ELSE NULL
    END                                                      AS exclusion_reason
FROM raw_online_retail;

-- 2) Valid sales lines: numeric invoice, quantity > 0, price > 0
CREATE OR REPLACE VIEW vw_sales_lines AS
SELECT * FROM vw_lines_classified
WHERE invoice_type = 'sale' AND exclusion_reason IS NULL;

-- 3) Valid cancellation lines: C invoice, quantity < 0, price > 0 (analysed separately)
CREATE OR REPLACE VIEW vw_cancellation_lines AS
SELECT * FROM vw_lines_classified
WHERE invoice_type = 'cancellation' AND exclusion_reason IS NULL;

-- 4) Lines kept out of sales/cancellations, with the reason (nothing is lost silently)
CREATE OR REPLACE VIEW vw_excluded_lines AS
SELECT * FROM vw_lines_classified
WHERE exclusion_reason IS NOT NULL;

-- 5) Sales that can be tied to a customer (for customer analysis only)
CREATE OR REPLACE VIEW vw_sales_customers AS
SELECT * FROM vw_sales_lines
WHERE has_customer = 1;

-- ---------- Checks ----------

-- A) Reconciliation: the three parts must add up to 1,067,371
SELECT 'sales'         AS part, COUNT(*) AS line_count FROM vw_sales_lines
UNION ALL SELECT 'cancellations', COUNT(*) FROM vw_cancellation_lines
UNION ALL SELECT 'excluded',      COUNT(*) FROM vw_excluded_lines
UNION ALL SELECT 'raw_total',     COUNT(*) FROM raw_online_retail;

-- B) Why lines were excluded
SELECT exclusion_reason, COUNT(*) AS line_count, ROUND(SUM(line_value), 2) AS value
FROM vw_excluded_lines
GROUP BY exclusion_reason
ORDER BY line_count DESC;

-- C) Revenue snapshot: all sales lines vs product-only vs cancellations
SELECT
    ROUND(SUM(line_value), 2)                                   AS gross_sales_all_codes,
    ROUND(SUM(CASE WHEN is_product = 1 THEN line_value END), 2) AS gross_sales_products_only,
    COUNT(DISTINCT invoice)                                     AS sale_invoices
FROM vw_sales_lines;

SELECT ROUND(SUM(line_value), 2) AS cancellation_value,
       COUNT(DISTINCT invoice)   AS cancellation_invoices
FROM vw_cancellation_lines;