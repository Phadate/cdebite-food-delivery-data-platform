from datetime import UTC, datetime
from pathlib import Path
from typing import Any, Self

import pyarrow as pa
import pyarrow.parquet as pq
import pytest

from ingestion import postgres_extractor


class FakeCursor:
    def __init__(
        self,
        batches: list[list[tuple[Any, ...]]],
        description: list[tuple[str]] | None,
    ) -> None:
        self.batches = batches
        self.description = description
        self.query: Any = None
        self.params: Any = None

    def __enter__(self) -> Self:
        return self

    def __exit__(self, *_: object) -> None:
        return None

    def execute(self, query: Any, params: Any) -> None:
        self.query = query
        self.params = params

    def fetchmany(self, _: int) -> list[tuple[Any, ...]]:
        if self.batches:
            return self.batches.pop(0)
        return []


class FakeConnection:
    def __init__(self, cursor: FakeCursor) -> None:
        self.fake_cursor = cursor
        self.cursor_calls = 0

    def cursor(self) -> FakeCursor:
        self.cursor_calls += 1
        return self.fake_cursor


def test_export_table_to_parquet_uses_safe_identifiers_and_writes_batches(
    tmp_path: Path,
    monkeypatch,
) -> None:
    cursor = FakeCursor(
        [
            [(1, {"status": "ok"}), (2, {"status": "done"})],
            [(3, {"status": "late"})],
        ],
        [("id",), ("properties",)],
    )
    connection = FakeConnection(cursor)
    monkeypatch.setattr(postgres_extractor, "POSTGRES_SCHEMA", "public")

    count = postgres_extractor.export_table_to_parquet(
        connection,
        "orders; DROP TABLE users",
        tmp_path,
        batch_size=2,
        watermark_col="updated_at; DROP TABLE users",
        since_ts="2026-12-20T00:00:00Z",
        until_ts="2026-12-21T00:00:00Z",
    )

    assert count == 3
    assert cursor.params == [
        "2026-12-20T00:00:00Z",
        "2026-12-21T00:00:00Z",
    ]
    assert cursor.query.seq[1].string == "public"
    assert cursor.query.seq[3].string == "orders; DROP TABLE users"
    assert cursor.query.seq[-1].seq[0].string == "updated_at; DROP TABLE users"

    output_files = sorted(
        tmp_path.glob("postgres/orders; DROP TABLE users/ingest_date=*/part-*.parquet")
    )
    assert len(output_files) == 2
    rows = pq.read_table(output_files[0]).to_pylist()
    assert rows[0]["id"] == 1
    assert rows[0]["properties"] == '{"status": "ok"}'
    assert rows[0]["_source_table"] == "orders; DROP TABLE users"


def test_export_table_to_parquet_rejects_invalid_batch_size(tmp_path: Path) -> None:
    connection = FakeConnection(FakeCursor([], [("id",)]))

    with pytest.raises(ValueError, match="batch_size"):
        postgres_extractor.export_table_to_parquet(
            connection,
            "orders",
            tmp_path,
            batch_size=0,
        )

    assert connection.cursor_calls == 0


def test_export_table_to_parquet_keeps_each_batch_in_a_distinct_partition(
    tmp_path: Path,
) -> None:
    cursor = FakeCursor([[(1, "ok")]], [("id",), ("status",)])
    connection = FakeConnection(cursor)

    count = postgres_extractor.export_table_to_parquet(
        connection,
        "orders",
        tmp_path,
        batch_id="scheduled__2026-12-22T00:00:00+00:00",
    )

    assert count == 1
    output_files = list(
        tmp_path.glob(
            "postgres/orders/ingest_date=*/"
            "batch_id=scheduled__2026-12-22T00_00_00_00_00/part-*.parquet"
        )
    )
    assert len(output_files) == 1


def test_get_local_watermarks_uses_only_legacy_full_load_partitions(
    tmp_path: Path,
) -> None:
    timestamp = pa.array(
        [
            datetime(2026, 12, 20, tzinfo=UTC),
            datetime(2026, 12, 21, tzinfo=UTC),
        ],
        type=pa.timestamp("us", tz="UTC"),
    )
    for table_name, watermark_col in postgres_extractor.WATERMARK_COLUMNS.items():
        baseline_dir = (
            tmp_path
            / "postgres"
            / table_name
            / "ingest_date=2026-12-21"
        )
        baseline_dir.mkdir(parents=True)
        pq.write_table(
            pa.table({watermark_col: timestamp}),
            baseline_dir / "part-00000.parquet",
        )
        batch_dir = baseline_dir / "batch_id=failed-run"
        batch_dir.mkdir()
        pq.write_table(
            pa.table(
                {
                    watermark_col: pa.array(
                        [datetime(2026, 12, 22, tzinfo=UTC)],
                        type=timestamp.type,
                    )
                }
            ),
            batch_dir / "part-00000.parquet",
        )

    assert postgres_extractor.get_local_watermarks(tmp_path) == {
        table_name: "2026-12-21T00:00:00+00:00"
        for table_name in postgres_extractor.WATERMARK_COLUMNS
    }


def test_export_table_to_parquet_requires_column_metadata(tmp_path: Path) -> None:
    cursor = FakeCursor([], None)
    connection = FakeConnection(cursor)

    with pytest.raises(RuntimeError, match="no column metadata"):
        postgres_extractor.export_table_to_parquet(
            connection,
            "orders",
            tmp_path,
        )
