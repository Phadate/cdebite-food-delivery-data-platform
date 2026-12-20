import json
from datetime import UTC, datetime
from pathlib import Path

import pytest

from ingestion import s3_extractor


class FakeS3Client:
    def __init__(self, objects: list[dict], object_data: dict[str, bytes]) -> None:
        self.objects = objects
        self.object_data = object_data

    def get_paginator(self, operation: str):
        assert operation == "list_objects_v2"
        return self

    def paginate(self, **_: object):
        yield {"Contents": self.objects}

    def download_fileobj(
        self,
        bucket: str,
        key: str,
        target,
    ) -> None:
        assert bucket == "cde-bucket"
        target.write(self.object_data[key])


def test_extract_s3_prefix_downloads_parquet_and_writes_metadata(
    tmp_path: Path,
) -> None:
    client = FakeS3Client(
        [
            {
                "Key": "app_events/year=2026/month=12/day=20/part-00000.parquet",
                "ETag": '"etag"',
                "Size": 5,
                "LastModified": datetime(2026, 12, 20, tzinfo=UTC),
            },
            {
                "Key": "app_events/year=2026/month=12/day=20/README.txt",
                "Size": 10,
            },
        ],
        {"app_events/year=2026/month=12/day=20/part-00000.parquet": b"PARQ!"},
    )

    count = s3_extractor.extract_s3_prefix(
        client,
        "cde-bucket",
        "app_events/",
        "app_events",
        tmp_path,
    )

    output_path = (
        tmp_path
        / "s3"
        / "app_events"
        / "year=2026"
        / "month=12"
        / "day=20"
        / "part-00000.parquet"
    )
    metadata = json.loads(
        output_path.with_suffix(".metadata.json").read_text(encoding="utf-8")
    )

    assert count == 1
    assert output_path.read_bytes() == b"PARQ!"
    assert metadata["_source_bucket"] == "cde-bucket"
    assert metadata["_source_key"].endswith("part-00000.parquet")
    assert metadata["_source_etag"] == '"etag"'

    count = s3_extractor.extract_s3_prefix(
        client,
        "cde-bucket",
        "app_events/",
        "app_events",
        tmp_path,
    )

    assert count == 0
    assert output_path.read_bytes() == b"PARQ!"


def test_relative_s3_path_rejects_parent_directory() -> None:
    with pytest.raises(ValueError, match="cannot be mapped"):
        s3_extractor.relative_s3_path(
            "app_events/../secret.parquet",
            "app_events/",
        )


def test_combine_s3_prefix() -> None:
    assert (
        s3_extractor.combine_s3_prefix("cdebite/", "app_events/")
        == "cdebite/app_events/"
    )
