"""Load the raw Online Retail II CSV into MySQL (run once).

Raw layer: values are kept as they are in the file. Only column names are
standardised and types are set explicitly so later SQL works on real
dates and numbers. A missing Customer ID stays NULL (never 0).
"""

import pandas as pd
from sqlalchemy import text
from sqlalchemy.types import DECIMAL, DATETIME, INTEGER, VARCHAR

from database import PROJECT_ROOT, mysql_engine

raw_file_path = PROJECT_ROOT / "01_raw_data" / "online_retail_II" / "online_retail_II.csv"
target_table = "raw_online_retail"

if not raw_file_path.is_file():
    raise FileNotFoundError(f"CSV file not found: {raw_file_path}")
print(f"Source file verified: {raw_file_path}")

raw_df = pd.read_csv(
    raw_file_path,
    encoding="latin1",
    parse_dates=["InvoiceDate"],
    dtype={"Invoice": "string", "StockCode": "string", "Description": "string",
           "Country": "string"},
)
print(f"CSV loaded successfully: {len(raw_df):,} rows")

raw_df.columns = (
    raw_df.columns.str.strip().str.lower()
    .str.replace(" ", "_", regex=False).str.replace("/", "_", regex=False)
)
# Customer ID is read as float because of the blanks; keep it a nullable integer
raw_df["customer_id"] = raw_df["customer_id"].astype("Int64")

column_types = {
    "invoice": VARCHAR(20),
    "stockcode": VARCHAR(20),
    "description": VARCHAR(255),
    "quantity": INTEGER,
    "invoicedate": DATETIME,
    "price": DECIMAL(12, 4),
    "customer_id": INTEGER,
    "country": VARCHAR(100),
}

with mysql_engine.begin() as conn:
    raw_df.to_sql(
        name=target_table,
        con=conn,
        if_exists="fail",  # to reload: DROP TABLE raw_online_retail; first
        index=False,
        chunksize=10000,
        method="multi",
        dtype=column_types,
    )
    total_rows = conn.execute(text(f"SELECT COUNT(*) FROM {target_table}")).scalar_one()

print("=" * 50)
print("DATA LOADING COMPLETED")
print(f"Target table: {target_table}")
print(f"Loaded rows: {total_rows:,}")
print("=" * 50)
