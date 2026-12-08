-- 02_profiling.sql : understand the odd rows BEFORE deciding any cleaning rule.
-- Nothing is modified here, SELECT only.

-- 1) Invoice prefixes: normal invoices are 6 digits; anything else has a meaning
SELECT
    CASE WHEN invoice REGEXP '^[0-9]+$' THEN 'numeric' ELSE LEFT(invoice, 1) END AS invoice_type,
    COUNT(*)                 AS line_count,
    COUNT(DISTINCT invoice)  AS invoice_count,
    SUM(quantity < 0)        AS negative_qty_lines,
    SUM(price = 0)           AS zero_price_lines
FROM raw_online_retail
GROUP BY invoice_type
ORDER BY line_count DESC;

-- 2) Negative quantity on invoices that are NOT cancellations (the ~3.4k gap)
SELECT
    COUNT(*)                     AS line_count,
    SUM(price = 0)               AS with_zero_price,
    SUM(customer_id IS NULL)     AS without_customer,
    SUM(description IS NULL)     AS without_description
FROM raw_online_retail
WHERE quantity < 0 AND invoice NOT LIKE 'C%';

-- 3) Zero-price lines: who are they?
SELECT
    COUNT(*)                     AS line_count,
    SUM(customer_id IS NULL)     AS without_customer,
    SUM(description IS NULL)     AS without_description,
    SUM(quantity < 0)            AS negative_qty,
    MIN(quantity)                AS min_qty,
    MAX(quantity)                AS max_qty
FROM raw_online_retail
WHERE price = 0;

-- 4) The negative-price rows (5 expected) in full
SELECT * FROM raw_online_retail WHERE price < 0;

-- 5) Stock codes that are not ordinary products (POST, DOT, M, BANK CHARGES, ...)
SELECT
    stockcode,
    MIN(description)       AS sample_description,
    COUNT(*)               AS line_count,
    ROUND(SUM(quantity * price), 2) AS value
FROM raw_online_retail
WHERE stockcode NOT REGEXP '^[0-9]{5}'
GROUP BY stockcode
ORDER BY line_count DESC;

-- 6) Cancellation lines with a positive quantity (should be 0 or tiny)
SELECT COUNT(*) AS c_invoices_with_positive_qty
FROM raw_online_retail
WHERE invoice LIKE 'C%' AND quantity > 0;

-- 7) Exact duplicate lines (same values in every column)
SELECT COALESCE(SUM(copies - 1), 0) AS extra_duplicate_lines
FROM (
    SELECT COUNT(*) AS copies
    FROM raw_online_retail
    GROUP BY invoice, stockcode, description, quantity, invoicedate, price, customer_id, country
    HAVING COUNT(*) > 1
) AS d;

-- 8) Missing customer id: how much money and which countries?
SELECT
    customer_id IS NULL                               AS missing_customer,
    COUNT(*)                                          AS line_count,
    COUNT(DISTINCT invoice)                           AS invoice_count,
    ROUND(SUM(quantity * price), 2)                   AS net_value
FROM raw_online_retail
GROUP BY missing_customer;

-- 9) One invoice, one customer, one date? (granularity check)
SELECT
    SUM(n_customers > 1) AS invoices_with_many_customers,
    SUM(n_dates > 1)     AS invoices_with_many_dates,
    SUM(n_countries > 1) AS invoices_with_many_countries
FROM (
    SELECT invoice,
           COUNT(DISTINCT customer_id) AS n_customers,
           COUNT(DISTINCT invoicedate) AS n_dates,
           COUNT(DISTINCT country)     AS n_countries
    FROM raw_online_retail
    GROUP BY invoice
) AS t;

-- 10) Countries (43 expected) with value
SELECT country, COUNT(DISTINCT invoice) AS invoices,
       ROUND(SUM(quantity * price), 2) AS net_value
FROM raw_online_retail
GROUP BY country
ORDER BY net_value DESC;

-- 11) Lines per month: look for gaps or odd months
SELECT DATE_FORMAT(invoicedate, '%Y-%m') AS month, COUNT(*) AS line_count
FROM raw_online_retail
GROUP BY month
ORDER BY month;