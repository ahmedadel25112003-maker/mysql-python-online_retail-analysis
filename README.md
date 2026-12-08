# Online Retail II — End-to-End Retail Sales & Customer Analytics

An end-to-end analysis of two years of transactions from a UK online gift retailer, built the way a data analyst would work inside a company: start from raw data, find its problems, fix them with documented rules, and answer real business questions.

**Stack:** MySQL · SQL · Python · Pandas · SQLAlchemy · Matplotlib · Jupyter
**Read first:** [Executive Summary](EXECUTIVE_SUMMARY.md) (one page, for decision makers). This README tells the full story: data, questions, method, problems found, results.

---

## 1. The data

| | |
|---|---|
| **Dataset** | Online Retail II |
| **Source** | UCI Machine Learning Repository (ID 502), creator Daqing Chen, DOI [10.24432/C5CG6D](https://doi.org/10.24432/C5CG6D). A copy is also on Kaggle. |
| **Business** | UK-registered online retailer with no physical shops, selling gifts and novelty items; many customers are wholesalers |
| **Period** | 1 Dec 2009 – 9 Dec 2011 |
| **Size** | 1,067,371 rows, 8 columns |

**Granularity: one row = one product line inside one invoice.** An invoice appears in several rows, so counting rows is not counting orders. Orders are counted by distinct invoice.

| Column | Meaning |
|---|---|
| `Invoice` | Invoice number. A leading `C` marks a cancellation. |
| `StockCode` | Product code |
| `Description` | Product name |
| `Quantity` | Units (negative values exist) |
| `InvoiceDate` | Date and time |
| `Price` | Unit price in GBP |
| `Customer ID` | Customer (often missing) |
| `Country` | Customer country |

The raw data is not included in this repository. Download it from the source above and place the CSV at `01_raw_data/online_retail_II/online_retail_II.csv`.

## 2. Business questions

Five questions drive the project; each is answered by SQL in `05_analysis.sql`.

| # | Theme | Main question |
|---|---|---|
| Q1 | Cancellations and data quality | How much revenue is cancelled, where, and how reliable is the data? |
| Q2 | Time trend and seasonality | How does revenue move over time, and when does the business peak? |
| Q3 | Products | Which products earn the money, and how concentrated is revenue? |
| Q4 | Customers | Who are the valuable customers, and how much do we depend on them? |
| Q5 | Geography | Which markets matter, and how dependent is the business on the UK? |

**Definitions used everywhere**

- **Revenue** = merchandise revenue: product lines only (no postage, fees or vouchers), valid sales only, exact duplicates removed.
- **Order** = a valid sales invoice that contains at least one product line.
- **AOV** (average order value) = revenue ÷ orders.
- **Cancellations** are analysed separately from sales, never silently netted out.
- **Customer analysis** uses only rows with a customer ID.
- **December 2011** is incomplete and never compared with a full month.

## 3. Approach: SQL thinks, Python runs

```
Explore → Profile → Clean → Shape → Analyze → Visualize
```

| | SQL (inside MySQL) | Python |
|---|---|---|
| **Role** | All cleaning, classification, aggregation and metric logic | Runs the SQL files in order, receives results as DataFrames, validates them, draws charts |
| **Why** | Closest to the data, fast on a million rows, rules live in reviewable files and Views | Orchestration and presentation; no business rule is written twice |

The notebooks contain no cleaning or metric logic. Each one runs the SQL file with the same number and displays the results. If a rule changes, it changes in exactly one place.

## 4. Project structure

```
Project_03_Online_Retail_II_Analysis/
├── .env                          # DB credentials (not committed)
├── .gitignore
├── README.md
├── EXECUTIVE_SUMMARY.md
├── 01_raw_data/online_retail_II/online_retail_II.csv   # not committed
├── 02_sql_scripts/
│   ├── 00_create_database.sql
│   ├── 01_explore.sql
│   ├── 02_profiling.sql
│   ├── 03_cleaning_views.sql
│   ├── 04_shaping.sql
│   ├── 05_analysis.sql
│   └── 05b_net_revenue_checks.sql    # verification of the two cancelled mega-orders
├── 03_python_scripts/setup/
│   ├── database.py                   # shared MySQL connection
│   ├── sql_runner.py                 # runs .sql files, returns DataFrames
│   └── 01_connect_and_load.py        # one-off CSV → MySQL load
└── 04_notebooks/
    ├── 01_exploration.ipynb          # runs 01_explore.sql
    ├── 02_profiling.ipynb            # runs 02_profiling.sql
    ├── 03_cleaning.ipynb             # runs 03_cleaning_views.sql
    ├── 04_shaping.ipynb              # runs 04_shaping.sql
    ├── 05_analysis.ipynb             # runs 05_analysis.sql, saves results
    ├── 06_visualization.ipynb        # charts from the saved results
    └── outputs/
        ├── results/                  # 24 CSVs written by 05_analysis
        └── figures/                  # charts used below
```

## 5. The shared building blocks

Three small Python files remove repetition, so every notebook connects and executes SQL the same way.

**`database.py`: one connection for the whole project**
- Credentials come from the `.env` file (`MYSQL_USER`, `MYSQL_PASSWORD`, optional `MYSQL_HOST`, `MYSQL_PORT`, `MYSQL_DB`). Nothing is hard-coded.
- It finds the **project root by looking for the `02_sql_scripts` folder**, so the code works wherever the file is placed. A missing variable raises a message naming it.
- One reusable SQLAlchemy engine is shared by all scripts.

**`sql_runner.py`: run SQL files from Python**
- `run_sql_file("05_analysis.sql")` executes every statement in order and returns one result per statement: a DataFrame for queries, a row count for DDL.
- Its statement splitter understands quotes and comments, so a `;` inside text or a comment does not break a query. Comments are replaced by a space so tokens cannot glue together.
- Scope is deliberate: plain `SELECT` and `CREATE VIEW` only. `DELIMITER`, stored procedures and triggers are rejected with a clear error, because they are a client feature of MySQL Workbench, not SQL.

**`01_connect_and_load.py`: load the raw file once**
- Standardises column names (`customer_id`, `invoicedate`, ...) and sets explicit types: `DATETIME` for dates, `DECIMAL(12,4)` for price, nullable integer for `customer_id`. A missing customer stays `NULL`, never `0`.

## 6. Data quality: what we found and what we decided

Nothing was deleted before it was understood. Profiling showed what each odd group of rows meant, and each got an explicit rule.

| Finding | How it was found | Decision |
|---|---|---|
| 243,007 lines (22.8%) have no customer ID | explore | Keep as `NULL`. They stay in sales, product and country analysis; they are excluded from customer analysis only. About 13% of merchandise revenue has no customer. |
| 19,494 lines on `C` invoices (cancellations) | explore | Analysed separately from sales |
| 6,202 lines with price 0, including 3,457 negative-quantity lines on non-`C` invoices (none with a customer) | profiling | Stock adjustments, not sales: excluded |
| 6 lines on `A` invoices: "Adjust bad debt", prices as low as −£53,594, total −£147,614 | profiling | Accounting entries: excluded |
| Non-product stock codes (`POST`, `DOT`, `M`, `AMAZONFEE`, `BANK CHARGES`, gift vouchers, test codes) | profiling | Flagged `is_product = 0`; excluded from merchandise revenue |
| 33,757 exact duplicate sales lines (2.4% of sales value, £496K) | profiling | Removed with `DISTINCT` in `04_shaping.sql`. Reversible: delete the keyword and re-run. |
| 83 invoices carry more than one timestamp | profiling | Order date = earliest line time |
| **Two huge orders cancelled minutes later** (74,215 jars £77K, cancelled after 16 min; 80,995 paper-craft items £168K, cancelled after 12 min) | analysis showed 95–100% cancellation on two top-ranked products and an implausible top customer; confirmed in `05b` | The four lines are excluded (`order_cancelled_within_minutes`). Without this, revenue, orders, AOV, rankings and December 2011 were all distorted. |
| `EIRE`, `RSA`, `USA` country labels | profiling | Standardised to Ireland, South Africa, United States |
| December 2011 has 9 days of data | monthly view | Flagged incomplete, excluded from growth |

**Every raw line ends up in exactly one place:** valid sales, valid cancellations, or an excluded group with a stated reason. A reconciliation check (sales + cancellations + excluded = raw rows) runs in `03_cleaning.ipynb`, and a second check in `04_shaping.ipynb` verifies that the invoice table equals the line table in revenue and units.

### Engineering problems caught along the way

| Problem | Fix |
|---|---|
| Hard-coded folder depth made the scripts fail once files moved into `setup/` | Project root is detected by locating `02_sql_scripts` |
| `lines` used as a column alias is a reserved word in MySQL | Renamed to `line_count` |
| A block comment between two words glued them together (`SELECT/*c*/1` became `SELECT1`) | Comments are replaced by a space |
| SQLAlchemy `text()` can read `:name` inside a string as a parameter | Colons are escaped before execution |
| A pasted extra query made a notebook receive 28 results instead of 24 | Notebooks check the expected number of results and print the list when it differs |

## 7. Results

All figures come from the final run of `05_analysis.sql` (files in `04_notebooks/outputs/results/`).

### Headline numbers

| Metric | Value |
|---|---|
| Merchandise revenue | £19,397,039 (gross including postage and fees: £19,831,967) |
| Orders / AOV | 39,514 / £490.89 |
| Customers with an ID | 5,852 |
| Units sold / products | 11,032,564 / 4,706 |

### Q1 · Cancellations

- 8,289 cancellation invoices = **17.1%** of all invoices but only **£1.28M = 6.2%** of sales value: cancellations are numerous and small (an average cancellation is about 30% of an average sale).
- Monthly rate runs from 3.1% to 10.8% (December 2010 highest, November lowest in both years). The UK holds 85% of cancelled value.
- Small export markets show extreme rates on small volumes: Singapore 48%, Hong Kong 41%, Norway 35%, Spain 16%. Large markets are low: Germany 3.1%, Netherlands 1.0%.
- Highest-rate products among the largest cancelled values: Pantry Chopping Board (82% of units sold were cancelled), White Cherry Lights (36%), Tea Time Party Bunting (27%).

![Cancellation rate by month](04_notebooks/outputs/figures/q1_cancel_rate_monthly.png)

### Q2 · Time and seasonality

- Revenue is **flat year over year: +2.1%** (Jan–Nov 2011 £8.78M vs £8.60M in 2010). February to April 2011 were below 2010 (−5.6%, −9.4%, −20.3%); May to September were above (+15.0%, +5.9%, +8.7%, +7.4%, +18.3%).
- **Autumn peak:** September–November is 36% of 2010 revenue and November alone 15% (£1.43M in November 2010, £1.45M in November 2011).
- Thursday has the most orders (8,167) and revenue (£4.01M). Sunday has the lowest order value among regular trading days (£370). Saturday has virtually no orders (30 in two years).

![Monthly revenue](04_notebooks/outputs/figures/q2_monthly_revenue.png)
![Year over year](04_notebooks/outputs/figures/q2_yoy.png)
![Seasonality](04_notebooks/outputs/figures/q2_seasonality.png)

### Q3 · Products

- **Top by revenue:** Regency Cakestand 3 Tier £330,590 (£12.49 each); White Hanging Heart T-Light Holder £261,169; Red Retrospot Jumbo Bag £182,681.
- **Best sellers by units are cheap:** World War 2 Gliders sold 106,139 units for £24,446 (£0.23 each), revenue rank 156.
- **Long tail, no single hero:** 1,040 of 4,706 products (22%) make 80% of revenue; the top 10 are only 7.6%. 282 products sold 10 units or fewer and 1,049 sold 100 or fewer.
- **High value, low volume:** vintage kitchen cabinets and furniture (45–76 units, £65–£206 each, £7K–£13K per product).

![Top products](04_notebooks/outputs/figures/q3_top_products.png)

### Q4 · Customers

- 5,852 customers, average revenue £2,875, average 6.3 orders, **72.6% buy more than once**.
- **High concentration:** top 10% of customers = 63% of customer revenue, top 20% = 77%, bottom 50% = 6.6%. Customers with 11+ orders are 15% of the base and 66% of revenue; one-order customers are 27% of the base and 3% of revenue.
- Largest customers: #18102 (UK, £581K), #14646 (Netherlands, £527K), #14156 and #14911 (both Ireland, £303K and £272K).
- **RFM segments** (simple fixed rules):

| Segment | Customers | Share of customers | Share of revenue |
|---|---|---|---|
| Champions | 1,399 | 23.9% | 69.6% |
| Loyal | 762 | 13.0% | 15.4% |
| Recent / New | 941 | 16.1% | 4.5% |
| Lost / Hibernating | 1,627 | 27.8% | 4.1% |
| Needs attention | 699 | 11.9% | 3.5% |
| At risk | 424 | 7.2% | 3.0% |

![Customer deciles](04_notebooks/outputs/figures/q4_deciles.png)
![RFM segments](04_notebooks/outputs/figures/q4_rfm.png)

### Q5 · Geography

- **UK = 85.3% of revenue** (£16.55M, 36,182 orders, AOV £458). Exports are 14.7% (£2.84M) but with a far higher order value (£853).
- Ireland: 3.2% of revenue from **only 3 customers**. Netherlands: 22 customers, AOV £2,545. Germany has the most export orders (753) at AOV £509. Australia: AOV £1,885.
- Small markets with high order values (5–50 orders): Singapore £1,645, Denmark £1,605, Hong Kong £1,518, Japan £1,304.

![Export markets](04_notebooks/outputs/figures/q5_export_markets.png)

## 8. Recommendations

1. **Protect the core accounts.** Account management and loyalty terms for the 1,399 Champions (70% of revenue).
2. **Win back at-risk customers.** 424 "At risk" and 699 "Needs attention" customers have already generated £1.1M.
3. **Plan from September.** Stock, staffing and campaigns around the autumn peak (over a third of the year).
4. **Investigate the February–April 2011 dip.** The data shows it but cannot explain it; check stock, promotions and key-account timing.
5. **Reduce dependence.** Develop the Netherlands, Germany, France and Australia; secure the three Irish accounts; the UK is 85%.
6. **Review the long tail.** 282 products sold 10 units or fewer; keep the high-value, low-volume lines.
7. **Check high-cancellation products** for description, quality or order-entry problems.
8. **Fix data capture.** Missing customer IDs (about 13% of revenue) and duplicate entries (about 2.4%).

## 9. Limitations

- **No costs or margins:** revenue is not profit.
- **Cancellation ≠ return.** A cancellation cannot be linked to its original order, and it is dated by the month it was recorded. The data does not say why anything was cancelled.
- **Judgement calls:** exact duplicates (£496K) and the two cancelled mega-orders were removed. Both rules are in the SQL and reversible.
- **Missing customer IDs** (about 13% of merchandise revenue) are outside all customer findings.
- **December 2011** is partial (to 9 December).
- **RFM** uses simple fixed thresholds, not a statistical model.
- **Small markets** (a handful of orders) show extreme rates and order values; read them with the order counts.
- **Open item:** product 84347 shows 18,750 cancelled units with almost no cancelled value, a pricing oddity not investigated further.
- Product rankings are before cancellations (they are small relative to sales for the top products).

## 10. How to run

**Requirements:** MySQL 8+ (window functions are used), Python 3.10+.

```bash
pip install pandas sqlalchemy pymysql python-dotenv matplotlib jupyter
```

1. Download the dataset and place the CSV at `01_raw_data/online_retail_II/online_retail_II.csv`.
2. Create `.env` in the project root:
   ```
   MYSQL_USER=your_user
   MYSQL_PASSWORD=your_password
   MYSQL_HOST=127.0.0.1
   MYSQL_PORT=3306
   MYSQL_DB=online_retail_analytics
   ```
3. Create the database with `02_sql_scripts/00_create_database.sql`.
4. Load the data once: `python 03_python_scripts/setup/01_connect_and_load.py` (expect 1,067,371 rows).
5. Run the notebooks in `04_notebooks/` in order, `01` to `06`. Each runs the SQL file with the same number. `04_shaping` rebuilds the analysis tables and takes a minute or more.

To reload the raw table, drop it first: `DROP TABLE raw_online_retail;`.

---

*Data: Chen, D. (2019). Online Retail II [Dataset]. UCI Machine Learning Repository. https://doi.org/10.24432/C5CG6D*
