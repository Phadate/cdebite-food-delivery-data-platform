import json
import os
from contextlib import closing
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

import boto3
import psycopg2
import psycopg2.extensions
import pyarrow as pa
import pyarrow.parquet as pq
from psycopg2 import sql

from ingestion.config import (
    AWS_REGION,
    AWS_SSM_PG_CREDENTIALS_PARAM,
    POSTGRES_SCHEMA,
)


def get_postgres_credentials() -> dict[str, Any]:
    """Retrieve PostgreSQL connection fields from an SSM SecureString JSON value."""
    ssm = boto3.Session(region_name=AWS_REGION).client("ssm")
    value = ssm.get_parameter(
        Name=AWS_SSM_PG_CREDENTIALS_PARAM,
        WithDecryption=True,
    )["Parameter"]["Value"]
    credentials: dict[str, Any] = json.loads(value)

    aliases = {
        "username": "user",
        "database": "dbname",
        "database_name": "dbname",
    }
    normalized = {aliases.get(key, key): val for key, val in credentials.items()}
    required = {"host", "dbname", "user", "password"}
    missing = required - normalized.keys()
    if missing:
        raise ValueError(f"Missing PostgreSQL credentials: {sorted(missing)}")

    port = normalized.get("port", os.getenv("SUPABASE_PG_PORT", "5432"))
    try:
        normalized["port"] = int(port)
    except (TypeError, ValueError) as exc:
        raise ValueError("SUPABASE_PG_PORT must be an integer") from exc

    normalized.setdefault("sslmode", "require")
    return normalized


def connect_to_postgres() -> psycopg2.extensions.connection:
    """Connect to PostgreSQL using credentials stored in SSM."""
    return psycopg2.connect(**get_postgres_credentials())


def rows_to_arrow_table(
    rows: list[tuple[Any, ...]],
    columns: list[str],
    table_name: str,
    ingested_at: str,
) -> pa.Table:
    """Convert a batch of DB rows into a PyArrow Table with ingestion metadata."""
    data: dict[str, list[Any]] = {col: [] for col in columns}
    for row in rows:
        for idx, col in enumerate(columns):
            val = row[idx]
            if isinstance(val, (dict, list)):
                val = json.dumps(val, default=str)
            data[col].append(val)

    data["_ingested_at"] = [ingested_at] * len(rows)
    data["_source_table"] = [table_name] * len(rows)
    return pa.Table.from_pydict(data)


def export_table_to_parquet(
    conn: psycopg2.extensions.connection,
    table_name: str,
    output_dir: Path,
    batch_size: int = 10_000,
    watermark_col: str | None = None,
    since_ts: str | None = None,
    until_ts: str | None = None,
) -> int:
    """Stream a table in batches and write Parquet part files. Returns total rows written."""
    if batch_size <= 0:
        raise ValueError("batch_size must be greater than zero")

    ingested_at = datetime.now(UTC).isoformat()
    run_date = datetime.now(UTC).strftime("%Y-%m-%d")
    table_out_dir = output_dir / "postgres" / table_name / f"ingest_date={run_date}"
    table_out_dir.mkdir(parents=True, exist_ok=True)

    query = sql.SQL("SELECT * FROM {}.{}").format(
        sql.Identifier(POSTGRES_SCHEMA),
        sql.Identifier(table_name),
    )
    params: list[Any] = []

    conditions: list[sql.Composable] = []
    if watermark_col and since_ts:
        conditions.append(sql.SQL("{} >= %s").format(sql.Identifier(watermark_col)))
        params.append(since_ts)
    if watermark_col and until_ts:
        conditions.append(sql.SQL("{} < %s").format(sql.Identifier(watermark_col)))
        params.append(until_ts)
    if conditions:
        query += sql.SQL(" WHERE ") + sql.SQL(" AND ").join(conditions)

    total_rows = 0
    part_idx = 0

    with conn.cursor() as cur:
        cur.execute(query, params)
        if cur.description is None:
            raise RuntimeError(
                f"PostgreSQL query returned no column metadata for {table_name}"
            )
        columns = [desc[0] for desc in cur.description]

        while True:
            batch = cur.fetchmany(batch_size)
            if not batch:
                break

            arrow_table = rows_to_arrow_table(batch, columns, table_name, ingested_at)
            out_file = table_out_dir / f"part-{part_idx:05d}.parquet"
            pq.write_table(arrow_table, out_file, compression="snappy")

            total_rows += len(batch)
            part_idx += 1

    return total_rows


def main() -> None:
    tables = ["users", "restaurants", "orders", "order_items", "payments", "couriers"]
    output_dir = Path(os.getenv("LOCAL_LANDING_DIR", "/tmp/cdebite_landing"))
    batch_size = int(os.getenv("PG_BATCH_SIZE", "10000"))

    with closing(connect_to_postgres()) as conn, conn:
        for tbl in tables:
            count = export_table_to_parquet(
                conn=conn,
                table_name=tbl,
                output_dir=output_dir,
                batch_size=batch_size,
            )
            print(f"{tbl}: wrote {count} rows to {output_dir}/postgres/{tbl}")


if __name__ == "__main__":
    main()
