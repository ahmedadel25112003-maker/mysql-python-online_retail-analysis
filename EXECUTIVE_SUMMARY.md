# Executive Summary — Online Retail II Analysis

**Scope:** every transaction of a UK-based online gift retailer, 1 Dec 2009 – 9 Dec 2011 (1,067,371 invoice lines).
**Question:** how do sales, products, customers and markets perform, and where should the business act?
**Method:** data cleaned and analysed in MySQL (SQL scripts), orchestrated and charted with Python. Full method in the [README](README.md).

## Bottom line

This is a **wholesale-style business that is highly concentrated**: about 15% of customers (876 who ordered 11+ times) generate two thirds of revenue, 85% of sales come from the UK, and trading peaks sharply in autumn. Revenue was **roughly flat year over year (+2.1%, Jan–Nov 2011 vs 2010)**, so growth will have to come from protecting the core customers, using the autumn peak better, and widening the export base.

## Headline numbers

| Metric | Value |
|---|---|
| Merchandise revenue (2 years) | **£19.40M** |
| Orders / average order value | **39,514** / **£490.89** |
| Active customers (with an ID) | **5,852** |
| Products sold | **4,706** |
| Cancelled value | **£1.28M = 6.2%** of sales value |

*Revenue means merchandise only (product lines, no postage or fees), after removing exact duplicates and two verified order-then-cancel pairs.*

## Key findings

1. **Customers are concentrated.** The top 10% of customers (586) bring **63%** of customer revenue; the top 20% bring 77%. Customers with 11+ orders are 15% of the base but **66%** of revenue. 27% of customers ordered only once and add 3%.
2. **Strong autumn seasonality, flat trend.** September–November is **36%** of a year's revenue and November alone **15%**. Jan–Nov 2011 grew only **+2.1%** over 2010, with a weak February–April 2011 (−5.6%, −9.4%, −20.3%) offset by May–September gains.
3. **The UK is the business; exports are small but valuable per order.** UK = **85%** of revenue and 91% of customers. Export orders are worth **£853** on average against **£457** in the UK. Ireland (3.2% of revenue) rests on only **3 customers**; the Netherlands has the highest order value among large markets (£2,545).
4. **A wide catalogue with a long tail.** 22% of products (1,040 of 4,706) make 80% of revenue, yet the top 10 products are only 7.6%: no single hero product. 22% of products sold 100 units or fewer in two years. Best sellers by units are cheap items (e.g. a £0.23 glider kit: 106k units, £24k), while best sellers by revenue are mid-priced (Regency Cakestand: £12.49, £331k).
5. **Cancellations are frequent but small.** Cancellation invoices are **17%** of all invoices yet only **6.2%** of value (an average cancellation is about 30% the size of a sale). Rates are 3–11% by month. Some small export markets show very high rates (Singapore 48%, Hong Kong 41%, Norway 35%) on very small volumes.

## Recommendations

| # | Action | Evidence |
|---|---|---|
| 1 | **Protect the core accounts:** named account management and loyalty terms for the 1,399 "Champions" (24% of customers, 70% of revenue). | RFM segmentation |
| 2 | **Run a win-back programme** on "At risk" (424) and "Needs attention" (699) customers: £1.1M of revenue already earned from them. | RFM segmentation |
| 3 | **Plan stock and staffing from September.** Autumn carries over a third of annual revenue; Thursday and Tuesday are the busiest days, Saturday has almost no orders. | Seasonality, weekday view |
| 4 | **Investigate the February–April 2011 dip** (stock-outs? promotions? key-account timing?) before it repeats. The data shows the drop but not its cause. | Year-over-year view |
| 5 | **Reduce dependence on a few accounts and the UK:** develop Netherlands, Germany, France and Australia, and secure the three Irish accounts. | Geography, top customers |
| 6 | **Review the long tail:** 282 products sold 10 units or fewer; check range, pricing and storage cost. Keep high-value, low-volume lines (vintage furniture at £65–£206 per unit). | Product analysis |
| 7 | **Look into high-cancellation products** (e.g. Pantry Chopping Board 82% of units cancelled, White Cherry Lights 36%) for description, quality or order-entry problems. | Cancellation analysis |
| 8 | **Fix data capture:** about 13% of merchandise revenue has no customer ID, and duplicate entries inflate sales by about 2.4%. | Data profiling |

## What to keep in mind

- **Revenue is not profit:** the data has no costs or margins.
- **Cancellations are not proven returns:** the data cannot link a cancellation to the original order, and cancelled value is dated by the month of cancellation.
- **December 2011 is incomplete** (data ends 9 December) and is excluded from growth comparisons.
- **Two judgement calls are reversible:** exact duplicates were removed (−£496K, 2.4% of sales) and two huge orders cancelled within minutes (74,215 and 80,995 units) were excluded. Both are documented in the README.
- **Customer findings cover customers with an ID only** (about 87% of merchandise revenue).
- The RFM segments use simple fixed rules, not a statistical model.

## Suggested next steps

1. Add cost or margin data to turn revenue findings into profit findings.
2. Cohort and customer-lifetime-value analysis on the 5,852 identified customers.
3. A cleaner link between cancellations and original orders, if the source system can provide it.
