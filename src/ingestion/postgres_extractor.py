import json
import logging
import os
import re
from collections.abc import Mapping
from contextlib import closing
from datetime import UTC, datetime
from io import BytesIO
from pathlib import Path
from typing import Any

import boto3
import psycopg2
import psycopg2.extensions
import pyarrow as pa
import pyarrow.compute as pc
import pyarrow.parquet as pq
from psycopg2 import sql

from ingestion.config import (
    AWS_REGION,
    AWS_SSM_PG_CREDENTIALS_PARAM,
    POSTGRES_SCHEMA,
)

logger = logging.getLogger(__name__)

WATERMARK_COLUMNS = {
    "users": "updated_at",
    "restaurants": "updated_at",
    "orders": "updated_at",
    "payments": "updated_at",
}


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
    output_dir: Path | None,
    batch_size: int = 10_000,
    watermark_col: str | None = None,
    since_ts: str | None = None,
    until_ts: str | None = None,
    batch_id: str | None = None,
    landing_writer: Any | None = None,
) -> int:
    """Stream a table in batches to ADLS, or to a local directory for CLI use."""
    if batch_size <= 0:
        raise ValueError("batch_size must be greater than zero")
    if landing_writer is None and output_dir is None:
        raise ValueError("output_dir is required when no ADLS landing writer is set")

    ingested_at = datetime.now(UTC).isoformat()
    run_date = datetime.now(UTC).strftime("%Y-%m-%d")
    partition_path = f"ingest_date={run_date}"
    if batch_id:
        safe_batch_id = re.sub(r"[^A-Za-z0-9_.=-]", "_", batch_id)
        partition_path = f"{partition_path}/batch_id={safe_batch_id}"
    table_out_dir = (
        output_dir / "postgres" / table_name / partition_path
        if output_dir is not None
        else None
    )
    if table_out_dir is not None:
        table_out_dir.mkdir(parents=True, exist_ok=True)

    query = sql.SQL("SELECT * FROM {}.{}").format(
        sql.Identifier(POSTGRES_SCHEMA),
        sql.Identifier(table_name),
    )
    params: list[Any] = []

    conditions: list[sql.Composable] = []
    if watermark_col and since_ts:
        conditions.append(sql.SQL("{} > %s").format(sql.Identifier(watermark_col)))
        params.append(since_ts)
    if watermark_col and until_ts:
        if since_ts:
            conditions.append(
                sql.SQL("{} <= %s").format(sql.Identifier(watermark_col))
            )
        else:
            conditions.append(
                sql.SQL("({} <= %s OR {} IS NULL)").format(
                    sql.Identifier(watermark_col),
                    sql.Identifier(watermark_col),
                )
            )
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
            filename = f"part-{part_idx:05d}.parquet"
            if landing_writer is not None:
                parquet_buffer = BytesIO()
                pq.write_table(arrow_table, parquet_buffer, compression="snappy")
                landing_writer.write_bytes(
                    f"{table_name}/{partition_path}/{filename}",
                    parquet_buffer.getvalue(),
                )
            else:
                assert table_out_dir is not None
                pq.write_table(
                    arrow_table,
                    table_out_dir / filename,
                    compression="snappy",
                )

            total_rows += len(batch)
            part_idx += 1

    return total_rows


def get_table_watermark(
    conn: psycopg2.extensions.connection,
    table_name: str,
    watermark_col: str,
) -> Any | None:
    """Read a table's high watermark using safely quoted identifiers."""
    query = sql.SQL("SELECT MAX({}) FROM {}.{}").format(
        sql.Identifier(watermark_col),
        sql.Identifier(POSTGRES_SCHEMA),
        sql.Identifier(table_name),
    )
    with conn.cursor() as cur:
        cur.execute(query, [])
        result = cur.fetchone()
    return result[0] if result else None


def get_local_watermarks(output_dir: Path) -> dict[str, str]:
    """Find max timestamps in legacy full-load files for checkpoint bootstrap."""
    watermarks: dict[str, str] = {}
    for table_name, watermark_col in WATERMARK_COLUMNS.items():
        table_dir = output_dir / "postgres" / table_name
        values: list[Any] = []
        for parquet_path in table_dir.glob("ingest_date=*/part-*.parquet"):
            if watermark_col not in pq.read_schema(parquet_path).names:
                continue
            column = pq.read_table(parquet_path, columns=[watermark_col])[watermark_col]
            maximum = pc.max(column).as_py()
            if maximum is not None:
                values.append(maximum)
        if values:
            maximum_value = max(values)
            watermarks[table_name] = (
                maximum_value.isoformat()
                if isinstance(maximum_value, datetime)
                else str(maximum_value)
            )
    return watermarks


def main(
    watermarks: Mapping[str, str] | None = None,
    batch_id: str | None = None,
    landing_writer: Any | None = None,
) -> dict[str, str]:
    tables = ["users", "restaurants", "orders", "order_items", "payments", "couriers"]
    output_dir = (
        Path(os.getenv("LOCAL_LANDING_DIR", "/tmp/cdebite_landing"))
        if landing_writer is None
        else None
    )
    batch_size = int(os.getenv("PG_BATCH_SIZE", "10000"))
    previous_watermarks = watermarks or {}
    new_watermarks = dict(previous_watermarks)

    with closing(connect_to_postgres()) as conn:
        conn.set_session(isolation_level="REPEATABLE READ", readonly=True)
        with conn:
            for tbl in tables:
                watermark_col = WATERMARK_COLUMNS.get(tbl)
                since_ts = previous_watermarks.get(tbl) if watermark_col else None
                upper_value = (
                    get_table_watermark(conn, tbl, watermark_col)
                    if watermark_col
                    else None
                )
                until_ts = (
                    upper_value.isoformat()
                    if isinstance(upper_value, datetime)
                    else str(upper_value) if upper_value is not None else None
                )
                count = export_table_to_parquet(
                    conn=conn,
                    table_name=tbl,
                    output_dir=output_dir,
                    batch_size=batch_size,
                    watermark_col=watermark_col,
                    since_ts=since_ts,
                    until_ts=until_ts,
                    batch_id=batch_id,
                    landing_writer=landing_writer,
                )
                if watermark_col and until_ts is not None and (
                    since_ts is None or until_ts > since_ts
                ):
                    new_watermarks[tbl] = until_ts
                logger.info(
                    "Extracted PostgreSQL table=%s rows=%d output_path=%s",
                    tbl,
                    count,
                    (
                        output_dir / "postgres" / tbl
                        if output_dir is not None
                        else "ADLS landing"
                    ),
                )
    return new_watermarks


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)
    main()
