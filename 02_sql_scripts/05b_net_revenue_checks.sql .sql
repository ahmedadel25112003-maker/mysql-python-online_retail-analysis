-- 05b_net_revenue_checks.sql : verify the order-then-cancel outliers and rebuild
-- the key rankings NET of cancellations. SELECT only.
-- Net = merchandise sales (fact_sales_lines, no duplicates) + product cancellations
-- (vw_cancellation_lines, negative values).

-- 1) Every single line with 10,000+ units, in time order (the suspicious giants)
SELECT invoice, invoicedate, stockcode, description, quantity, price, customer_id, country,
       ROUND(quantity * price, 2) AS line_value
FROM raw_online_retail
WHERE ABS(quantity) >= 10000
ORDER BY invoicedate, invoice;

-- 2) Monthly revenue: gross sales vs cancellations vs net
SELECT
    s.invoice_month,
    ROUND(s.sales_value, 2)                               AS gross_sales,
    ROUND(COALESCE(c.cancel_value, 0), 2)                 AS cancellations,
    ROUND(s.sales_value + COALESCE(c.cancel_value, 0), 2) AS net_revenue
FROM (SELECT invoice_month, SUM(line_value) AS sales_value
      FROM fact_sales_lines WHERE is_product = 1 GROUP BY invoice_month) AS s
LEFT JOIN (SELECT invoice_month, SUM(line_value) AS cancel_value
           FROM vw_cancellation_lines WHERE is_product = 1 GROUP BY invoice_month) AS c
       ON c.invoice_month = s.invoice_month
ORDER BY s.invoice_month;

-- 3) Top 15 products by NET revenue
SELECT
    s.stockcode,
    s.description,
    s.sold_units,
    COALESCE(c.cancelled_units, 0)                         AS cancelled_units,
    ROUND(s.sold_value, 2)                                 AS gross_revenue,
    ROUND(s.sold_value + COALESCE(c.cancel_value, 0), 2)   AS net_revenue
FROM (SELECT stockcode, MAX(description) AS description,
             SUM(quantity) AS sold_units, SUM(line_value) AS sold_value
      FROM fact_sales_lines WHERE is_product = 1 GROUP BY stockcode) AS s
LEFT JOIN (SELECT stockcode, -SUM(quantity) AS cancelled_units, SUM(line_value) AS cancel_value
           FROM vw_cancellation_lines WHERE is_product = 1 GROUP BY stockcode) AS c
       ON c.stockcode = s.stockcode
ORDER BY net_revenue DESC
LIMIT 15;

-- 4) Top 10 customers by NET revenue
SELECT
    d.customer_id,
    d.country,
    d.orders,
    ROUND(d.revenue_products, 2)                                AS gross_revenue,
    ROUND(COALESCE(c.cancel_value, 0), 2)                       AS cancellations,
    ROUND(d.revenue_products + COALESCE(c.cancel_value, 0), 2)  AS net_revenue
FROM dim_customers AS d
LEFT JOIN (SELECT customer_id, SUM(line_value) AS cancel_value
           FROM vw_cancellation_lines WHERE is_product = 1 AND customer_id IS NOT NULL
           GROUP BY customer_id) AS c
       ON c.customer_id = d.customer_id
ORDER BY net_revenue DESC
LIMIT 10;