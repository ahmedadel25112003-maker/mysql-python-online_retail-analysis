-- 05_analysis.sql : answers to the five core business questions. SELECT only.
-- Definitions used everywhere:
--   Revenue  = merchandise revenue: product lines only (is_product = 1), after removing exact duplicates.
--              Postage / fees / vouchers / test codes are excluded from it (shown once in section 0).
--   Order    = a valid sales invoice that has at least one product line (revenue_products > 0).
--   AOV      = revenue / orders.
--   Customer = an invoice with a customer_id. Revenue with no customer id stays in sales,
--              product and country analysis, and is left out of customer analysis only.
--   Four lines of two verified order-then-cancel pairs are excluded in 03 (order_cancelled_within_minutes).
--   Dec 2011 is incomplete (data stops on 2011-12-09): never compare it with a full month.
--   Section 1 compares like with like: both sides taken from the views (before duplicate removal).

-- =====================================================================
-- 0) Headline KPIs
-- =====================================================================
SELECT
    ROUND(SUM(revenue_products), 2)              AS merchandise_revenue,
    ROUND(SUM(revenue_all), 2)                   AS gross_revenue_all_codes,
    COUNT(*)                                     AS orders,
    ROUND(SUM(revenue_products) / COUNT(*), 2)   AS avg_order_value,
    COUNT(DISTINCT customer_id)                  AS known_customers
FROM fact_invoices
WHERE revenue_products > 0;

SELECT
    SUM(quantity)               AS units_sold,
    COUNT(DISTINCT stockcode)   AS distinct_products
FROM fact_sales_lines
WHERE is_product = 1;

-- =====================================================================
-- Q1) Cancellations and data quality
-- =====================================================================

-- 1.1 Size of cancellations (all codes, like with like)
SELECT
    c.cancellation_invoices,
    s.sale_invoices,
    ROUND(100 * c.cancellation_invoices / (c.cancellation_invoices + s.sale_invoices), 1) AS pct_of_all_invoices,
    ROUND(-c.cancellation_value, 2)                                                       AS cancelled_value,
    ROUND(s.sales_value, 2)                                                               AS sales_value,
    ROUND(100 * -c.cancellation_value / s.sales_value, 1)                                 AS pct_of_sales_value
FROM (SELECT COUNT(DISTINCT invoice) AS cancellation_invoices, SUM(line_value) AS cancellation_value
      FROM vw_cancellation_lines) AS c
CROSS JOIN
     (SELECT COUNT(DISTINCT invoice) AS sale_invoices, SUM(line_value) AS sales_value
      FROM vw_sales_lines) AS s;

-- 1.2 Cancellation rate by month (month of the C invoice, not of the original sale)
SELECT
    s.invoice_month,
    ROUND(s.sales_value, 2)                                       AS sales_value,
    ROUND(-COALESCE(c.cancel_value, 0), 2)                        AS cancelled_value,
    ROUND(100 * -COALESCE(c.cancel_value, 0) / s.sales_value, 1)  AS cancel_rate_pct
FROM (SELECT invoice_month, SUM(line_value) AS sales_value
      FROM vw_sales_lines GROUP BY invoice_month) AS s
LEFT JOIN (SELECT invoice_month, SUM(line_value) AS cancel_value
           FROM vw_cancellation_lines GROUP BY invoice_month) AS c
       ON c.invoice_month = s.invoice_month
ORDER BY s.invoice_month;

-- 1.3 Products with the largest cancelled value (watch for same-day order/cancel pairs)
SELECT
    c.stockcode,
    c.description,
    c.cancelled_units,
    s.sold_units,
    ROUND(100 * c.cancelled_units / s.sold_units, 1) AS cancel_rate_pct,
    ROUND(c.cancelled_value, 2)                      AS cancelled_value
FROM (SELECT stockcode, MAX(description) AS description,
             -SUM(quantity) AS cancelled_units, -SUM(line_value) AS cancelled_value
      FROM vw_cancellation_lines
      WHERE is_product = 1
      GROUP BY stockcode
      ORDER BY cancelled_value DESC
      LIMIT 15) AS c
JOIN (SELECT stockcode, SUM(quantity) AS sold_units
      FROM vw_sales_lines GROUP BY stockcode) AS s
  ON s.stockcode = c.stockcode
ORDER BY c.cancelled_value DESC;

-- 1.4 Countries with the largest cancelled value
SELECT
    s.country,
    ROUND(s.sales_value, 2)                                 AS sales_value,
    ROUND(-c.cancel_value, 2)                               AS cancelled_value,
    ROUND(100 * -c.cancel_value / s.sales_value, 1)         AS cancel_rate_pct
FROM (SELECT country, SUM(line_value) AS sales_value FROM vw_sales_lines GROUP BY country) AS s
JOIN (SELECT country, SUM(line_value) AS cancel_value FROM vw_cancellation_lines GROUP BY country) AS c
  ON c.country = s.country
ORDER BY cancelled_value DESC
LIMIT 10;

-- 1.5 Data-quality summary: what was kept out of sales and why
SELECT exclusion_reason, COUNT(*) AS line_count, ROUND(SUM(line_value), 2) AS value
FROM vw_excluded_lines
GROUP BY exclusion_reason
ORDER BY line_count DESC;

-- 1.6 Impact of removing exact duplicates
SELECT
    (SELECT COUNT(*) FROM vw_sales_lines)                      AS lines_before,
    (SELECT COUNT(*) FROM fact_sales_lines)                    AS lines_after,
    (SELECT ROUND(SUM(line_value), 2) FROM vw_sales_lines)     AS revenue_before,
    (SELECT ROUND(SUM(line_value), 2) FROM fact_sales_lines)   AS revenue_after;

-- =====================================================================
-- Q2) Time trend and seasonality
-- =====================================================================

-- 2.1 Monthly revenue, orders, AOV and month-over-month growth
WITH m AS (
    SELECT invoice_month, COUNT(*) AS orders, SUM(revenue_products) AS revenue
    FROM fact_invoices
    WHERE revenue_products > 0
    GROUP BY invoice_month
)
SELECT
    invoice_month,
    orders,
    ROUND(revenue, 2)                      AS revenue,
    ROUND(revenue / orders, 2)             AS avg_order_value,
    CASE WHEN invoice_month < '2011-12-01' THEN 1 ELSE 0 END AS is_complete_month,
    CASE WHEN invoice_month = '2011-12-01' THEN NULL
         ELSE ROUND(100 * (revenue - LAG(revenue) OVER (ORDER BY invoice_month))
                    / LAG(revenue) OVER (ORDER BY invoice_month), 1)
    END                                    AS mom_growth_pct
FROM m
ORDER BY invoice_month;

-- 2.2 Year over year, same months (Jan-Nov 2010 vs Jan-Nov 2011)
SELECT
    month_no,
    ROUND(rev_2010, 2)                               AS revenue_2010,
    ROUND(rev_2011, 2)                               AS revenue_2011,
    ROUND(100 * (rev_2011 - rev_2010) / rev_2010, 1) AS yoy_growth_pct
FROM (
    SELECT MONTH(invoice_month) AS month_no,
           SUM(CASE WHEN YEAR(invoice_month) = 2010 THEN revenue_products END) AS rev_2010,
           SUM(CASE WHEN YEAR(invoice_month) = 2011 THEN revenue_products END) AS rev_2011
    FROM fact_invoices
    WHERE revenue_products > 0 AND invoice_month BETWEEN '2010-01-01' AND '2011-11-01'
    GROUP BY MONTH(invoice_month)
) AS y
ORDER BY month_no;

-- 2.3 Seasonality: each month's share of full-year 2010 revenue
SELECT
    MONTH(invoice_month)                                        AS month_no,
    ROUND(SUM(revenue_products), 2)                             AS revenue,
    ROUND(100 * SUM(revenue_products) / SUM(SUM(revenue_products)) OVER (), 1) AS share_of_year_pct
FROM fact_invoices
WHERE revenue_products > 0 AND YEAR(invoice_month) = 2010
GROUP BY MONTH(invoice_month)
ORDER BY month_no;

-- 2.4 Day of week
SELECT
    DAYNAME(invoice_date)                         AS weekday,
    COUNT(*)                                      AS orders,
    ROUND(SUM(revenue_products), 2)               AS revenue,
    ROUND(SUM(revenue_products) / COUNT(*), 2)    AS avg_order_value
FROM fact_invoices
WHERE revenue_products > 0
GROUP BY DAYOFWEEK(invoice_date), DAYNAME(invoice_date)
ORDER BY DAYOFWEEK(invoice_date);

-- =====================================================================
-- Q3) Products and revenue concentration
-- =====================================================================

-- 3.1 Top products by revenue and by units, with both ranks (are they the same products?)
WITH p AS (
    SELECT stockcode, MAX(description) AS description,
           SUM(quantity) AS units, SUM(line_value) AS revenue
    FROM fact_sales_lines
    WHERE is_product = 1
    GROUP BY stockcode
),
r AS (
    SELECT p.*,
           RANK() OVER (ORDER BY revenue DESC) AS revenue_rank,
           RANK() OVER (ORDER BY units DESC)   AS units_rank
    FROM p
)
SELECT stockcode, description, units, ROUND(revenue, 2) AS revenue,
       ROUND(revenue / units, 2) AS avg_unit_price, revenue_rank, units_rank
FROM r
WHERE revenue_rank <= 15 OR units_rank <= 15
ORDER BY revenue_rank;

-- 3.2 Concentration: how many products make 80% of revenue, and the top-10 share
SELECT
    COUNT(*)                                                      AS total_products,
    SUM(prev_cum / total < 0.8)                                   AS products_making_80pct,
    ROUND(100 * SUM(prev_cum / total < 0.8) / COUNT(*), 1)        AS pct_of_products,
    ROUND(100 * SUM(CASE WHEN rn <= 10 THEN revenue END) / MAX(total), 1) AS top10_share_pct
FROM (
    SELECT revenue,
           ROW_NUMBER() OVER (ORDER BY revenue DESC, stockcode) AS rn,
           COALESCE(SUM(revenue) OVER (ORDER BY revenue DESC, stockcode
                    ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING), 0) AS prev_cum,
           SUM(revenue) OVER () AS total
    FROM (SELECT stockcode, SUM(line_value) AS revenue
          FROM fact_sales_lines WHERE is_product = 1 GROUP BY stockcode) AS p
) AS t;

-- 3.3 High revenue despite low volume (revenue >= 5,000, fewest units first)
SELECT stockcode, MAX(description) AS description,
       SUM(quantity) AS units, ROUND(SUM(line_value), 2) AS revenue,
       ROUND(SUM(line_value) / SUM(quantity), 2) AS avg_unit_price
FROM fact_sales_lines
WHERE is_product = 1
GROUP BY stockcode
HAVING SUM(line_value) >= 5000
ORDER BY units ASC
LIMIT 15;

-- 3.4 Low-demand products: how many sold very few units in two years
SELECT
    COUNT(*)                   AS total_products,
    SUM(units <= 10)           AS sold_10_units_or_less,
    SUM(units <= 100)          AS sold_100_units_or_less
FROM (SELECT stockcode, SUM(quantity) AS units
      FROM fact_sales_lines WHERE is_product = 1 GROUP BY stockcode) AS p;

-- =====================================================================
-- Q4) Customers: behaviour and value
-- =====================================================================

-- 4.1 Customer KPIs
SELECT
    COUNT(*)                                          AS customers,
    ROUND(AVG(revenue_products), 2)                   AS avg_revenue_per_customer,
    ROUND(AVG(orders), 2)                             AS avg_orders_per_customer,
    ROUND(100 * SUM(orders > 1) / COUNT(*), 1)        AS repeat_customer_pct
FROM dim_customers
WHERE revenue_products > 0;

-- 4.2 Top 10 customers
SELECT
    customer_id, country, orders, units,
    ROUND(revenue_products, 2) AS revenue,
    ROUND(100 * revenue_products / SUM(revenue_products) OVER (), 2) AS share_of_customer_revenue_pct
FROM dim_customers
WHERE revenue_products > 0
ORDER BY revenue_products DESC
LIMIT 10;

-- 4.3 Concentration by decile (decile 1 = top 10% of customers)
SELECT
    decile,
    COUNT(*)                                         AS customers,
    ROUND(SUM(revenue_products), 2)                  AS revenue,
    ROUND(100 * SUM(revenue_products) / MAX(total), 1) AS share_pct
FROM (
    SELECT revenue_products,
           NTILE(10) OVER (ORDER BY revenue_products DESC) AS decile,
           SUM(revenue_products) OVER () AS total
    FROM dim_customers
    WHERE revenue_products > 0
) AS d
GROUP BY decile
ORDER BY decile;

-- 4.4 Purchase frequency
SELECT
    CASE WHEN orders = 1 THEN '1 order'
         WHEN orders = 2 THEN '2 orders'
         WHEN orders BETWEEN 3 AND 5 THEN '3-5 orders'
         WHEN orders BETWEEN 6 AND 10 THEN '6-10 orders'
         ELSE '11+ orders' END                       AS frequency_bucket,
    COUNT(*)                                         AS customers,
    ROUND(SUM(revenue_products), 2)                  AS revenue
FROM dim_customers
WHERE revenue_products > 0
GROUP BY frequency_bucket
ORDER BY MIN(orders);

-- 4.5 OPTIONAL: simple RFM segments (reference date = day after the last invoice)
WITH base AS (
    SELECT customer_id,
           DATEDIFF((SELECT DATE_ADD(MAX(invoice_date), INTERVAL 1 DAY) FROM fact_invoices),
                    last_order_date) AS recency_days,
           orders,
           revenue_products AS revenue
    FROM dim_customers
    WHERE revenue_products > 0
),
scored AS (
    SELECT customer_id, revenue,
           NTILE(5) OVER (ORDER BY recency_days DESC) AS r_score,
           CASE WHEN orders = 1 THEN 1 WHEN orders = 2 THEN 2 WHEN orders <= 4 THEN 3
                WHEN orders <= 9 THEN 4 ELSE 5 END     AS f_score
    FROM base
),
segmented AS (
    SELECT customer_id, revenue,
           CASE WHEN r_score >= 4 AND f_score >= 4 THEN 'Champions'
                WHEN f_score >= 4                  THEN 'Loyal'
                WHEN r_score >= 4                  THEN 'Recent / New'
                WHEN r_score <= 2 AND f_score >= 3 THEN 'At risk'
                WHEN r_score <= 2                  THEN 'Lost / Hibernating'
                ELSE 'Needs attention' END AS segment
    FROM scored
)
SELECT segment, COUNT(*) AS customers, ROUND(SUM(revenue), 2) AS revenue,
       ROUND(100 * SUM(revenue) / SUM(SUM(revenue)) OVER (), 1) AS revenue_share_pct
FROM segmented
GROUP BY segment
ORDER BY revenue DESC;

-- =====================================================================
-- Q5) Geography
-- =====================================================================

-- 5.1 Top 15 countries
SELECT
    country,
    ROUND(SUM(revenue_products), 2)                                   AS revenue,
    ROUND(100 * SUM(revenue_products) / SUM(SUM(revenue_products)) OVER (), 1) AS share_pct,
    COUNT(*)                                                          AS orders,
    COUNT(DISTINCT customer_id)                                       AS customers,
    ROUND(SUM(revenue_products) / COUNT(*), 2)                        AS avg_order_value
FROM fact_invoices
WHERE revenue_products > 0
GROUP BY country
ORDER BY revenue DESC
LIMIT 15;

-- 5.2 Dependence on the UK market
SELECT
    CASE WHEN country = 'United Kingdom' THEN 'United Kingdom' ELSE 'Export (all other)' END AS market,
    COUNT(*)                                                          AS orders,
    ROUND(SUM(revenue_products), 2)                                   AS revenue,
    ROUND(100 * SUM(revenue_products) / SUM(SUM(revenue_products)) OVER (), 1) AS share_pct,
    ROUND(SUM(revenue_products) / COUNT(*), 2)                        AS avg_order_value
FROM fact_invoices
WHERE revenue_products > 0
GROUP BY market
ORDER BY revenue DESC;

-- 5.3 Small markets (5 to 50 orders) with the highest order value
SELECT
    country,
    COUNT(*)                                   AS orders,
    ROUND(SUM(revenue_products), 2)            AS revenue,
    ROUND(SUM(revenue_products) / COUNT(*), 2) AS avg_order_value
FROM fact_invoices
WHERE revenue_products > 0
GROUP BY country
HAVING COUNT(*) BETWEEN 5 AND 50
ORDER BY avg_order_value DESC
LIMIT 10;