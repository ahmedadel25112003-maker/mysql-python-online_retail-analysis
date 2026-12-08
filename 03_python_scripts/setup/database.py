"""Shared MySQL connection for the Online Retail II project.

Credentials are read from the .env file in the project root, never hard-coded.
"""

from __future__ import annotations

import os
from pathlib import Path

from dotenv import load_dotenv
from sqlalchemy import URL, create_engine, text
from sqlalchemy.exc import SQLAlchemyError


def find_project_root(start: Path) -> Path:
    """Walk upward from `start` until the folder that contains 02_sql_scripts.

    This keeps the paths correct wherever this file lives
    (03_python_scripts/setup/ today, anywhere else tomorrow).
    """
    for folder in (start, *start.parents):
        if (folder / "02_sql_scripts").is_dir():
            return folder
    raise FileNotFoundError(
        "Project root not found: no parent folder contains '02_sql_scripts'."
    )


PROJECT_ROOT = find_project_root(Path(__file__).resolve().parent)

# Load environment variables from the project-level .env file
load_dotenv(PROJECT_ROOT / ".env")


def _require_env(name: str) -> str:
    value = os.getenv(name)
    if not value:
        raise RuntimeError(
            f"Missing environment variable {name}. "
            f"Add it to {PROJECT_ROOT / '.env'}"
        )
    return value


# Build the connection URL from separate fields (handles special characters
# in the password safely)
mysql_url = URL.create(
    "mysql+pymysql",
    username=_require_env("MYSQL_USER"),
    password=_require_env("MYSQL_PASSWORD"),
    host=os.getenv("MYSQL_HOST", "127.0.0.1"),
    port=int(os.getenv("MYSQL_PORT", "3306")),
    database=os.getenv("MYSQL_DB", "online_retail_analytics"),
)

# One reusable engine for the whole project
mysql_engine = create_engine(mysql_url, pool_pre_ping=True)


def test_connection() -> bool:
    """Check that the server answers and the right database is active."""
    try:
        with mysql_engine.connect() as conn:
            database_name = conn.execute(text("SELECT DATABASE()")).scalar_one()
            check = conn.execute(text("SELECT 1 AS connection_ok")).scalar_one()

        print(f"Database: {database_name}")
        print(f"Connection status: {check}")
        return True

    except SQLAlchemyError as exc:
        # Print only the exception type: the message can echo connection details
        print(f"Connection failed: {type(exc).__name__}")
        raise


if __name__ == "__main__":
    test_connection()
