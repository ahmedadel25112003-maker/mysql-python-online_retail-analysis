"""Execute SQL script files with the project's shared SQLAlchemy engine.

Each non-empty statement is executed in order. Statements that return rows are
collected as pandas DataFrames; DDL/DML statements are reported without a frame.
MySQL implicitly commits DDL (CREATE VIEW, etc.), so rollback is only
meaningful for plain DML.

Scope: ordinary SQL only (SELECT, CREATE VIEW, ...). DELIMITER, stored
procedures and triggers are intentionally unsupported.
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
import sys
from typing import Union

import pandas as pd
from sqlalchemy import text
from sqlalchemy.engine import CursorResult

# Make `database` importable no matter where Python is launched from
PYTHON_DIR = Path(__file__).resolve().parent
if str(PYTHON_DIR) not in sys.path:
    sys.path.insert(0, str(PYTHON_DIR))

from database import PROJECT_ROOT, mysql_engine  # noqa: E402

SQL_DIR = PROJECT_ROOT / "02_sql_scripts"


@dataclass
class StatementResult:
    """Outcome for one SQL statement; dataframe is None when no rows returned."""

    statement_number: int
    statement: str
    dataframe: Union[pd.DataFrame, None]
    rowcount: int


def split_sql_statements(sql: str) -> list[str]:
    """Split a script on semicolons that are outside strings and comments.

    Comments are removed (replaced by a single space so tokens never glue
    together). Quoted text is copied untouched, including any ';' inside it.
    """
    statements: list[str] = []
    buf: list[str] = []
    i = 0
    quote: str | None = None
    line_comment = False
    block_comment = False

    while i < len(sql):
        ch = sql[i]
        nxt = sql[i + 1] if i + 1 < len(sql) else ""

        if line_comment:
            if ch in "\r\n":
                line_comment = False
                buf.append(ch)
            i += 1
            continue
        if block_comment:
            if ch == "*" and nxt == "/":
                block_comment = False
                buf.append(" ")
                i += 2
            else:
                i += 1
            continue
        if quote:
            buf.append(ch)
            # Backslash escapes exist in '...' and "..." but not in `...`
            if ch == "\\" and quote in ("'", '"') and nxt:
                buf.append(nxt)
                i += 2
                continue
            if ch == quote:
                if nxt == quote:  # doubled quote ('' or "") is an escape
                    buf.append(nxt)
                    i += 2
                    continue
                quote = None
            i += 1
            continue

        if ch in ("'", '"', "`"):
            quote = ch
            buf.append(ch)
            i += 1
        elif ch == "-" and nxt == "-" and (i + 2 == len(sql) or sql[i + 2].isspace()):
            line_comment = True
            buf.append(" ")
            i += 2
        elif ch == "#":
            line_comment = True
            buf.append(" ")
            i += 1
        elif ch == "/" and nxt == "*":
            block_comment = True
            i += 2
        elif ch == ";":
            part = "".join(buf).strip()
            if part:
                statements.append(part)
            buf.clear()
            i += 1
        else:
            buf.append(ch)
            i += 1

    if quote:
        raise ValueError("SQL file ends inside a quoted value or identifier.")
    if block_comment:
        raise ValueError("SQL file ends inside a block comment.")
    part = "".join(buf).strip()
    if part:
        statements.append(part)
    if any(s.lstrip().upper().startswith("DELIMITER") for s in statements):
        raise ValueError("DELIMITER directives/stored procedures are not supported.")
    return statements


def _resolve_sql_file(sql_file: Union[str, Path]) -> Path:
    path = Path(sql_file)
    if not path.is_absolute():
        path = SQL_DIR / path
    path = path.resolve()
    if path.suffix.lower() != ".sql":
        raise ValueError("Only .sql files can be executed.")
    if not path.is_file():
        raise FileNotFoundError(f"SQL file not found: {path}")
    return path


def run_sql_file(sql_file: Union[str, Path]) -> list[StatementResult]:
    """Execute a .sql file and return one outcome per statement.

    SELECT/SHOW/DESCRIBE/EXPLAIN and other row-producing statements return a
    DataFrame. DDL/DML return dataframe=None and the driver's rowcount.
    Errors propagate.
    """
    path = _resolve_sql_file(sql_file)
    statements = split_sql_statements(path.read_text(encoding="utf-8-sig"))
    outcomes: list[StatementResult] = []

    with mysql_engine.begin() as connection:
        for number, statement in enumerate(statements, start=1):
            # text() treats ':name' as a bind parameter, which breaks literals
            # such as '2010-12-01 08:26:00'. Escaping every colon makes the
            # statement go to MySQL exactly as written.
            result: CursorResult = connection.execute(
                text(statement.replace(":", r"\:"))
            )
            frame = None
            if result.returns_rows:
                frame = pd.DataFrame(result.fetchall(), columns=list(result.keys()))
            outcomes.append(
                StatementResult(
                    statement_number=number,
                    statement=statement,
                    dataframe=frame,
                    rowcount=result.rowcount,
                )
            )
            result.close()
    return outcomes


def run_query(sql_file: Union[str, Path]) -> pd.DataFrame:
    """Convenience for notebooks: run a file and return its last result set."""
    frames = [o.dataframe for o in run_sql_file(sql_file) if o.dataframe is not None]
    if not frames:
        raise ValueError(f"{sql_file} returned no result set.")
    return frames[-1]


if __name__ == "__main__":
    for item in run_sql_file("01_explore.sql"):
        if item.dataframe is None:
            print(f"Statement {item.statement_number}: completed (rowcount={item.rowcount})")
        else:
            print(f"Statement {item.statement_number}: {len(item.dataframe):,} rows")
            print(item.dataframe.head())
