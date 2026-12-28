import hashlib
import json
import logging
import os
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

import boto3

from ingestion.config import (
    AWS_REGION,
    S3_BASE_PREFIX,
    S3_BUCKET,
    S3_EVENTS_PREFIX,
    S3_GPS_PREFIX,
)

logger = logging.getLogger(__name__)


def normalize_prefix(prefix: str) -> str:
    """Normalize an S3 prefix without allowing a parent-directory escape."""
    prefix = prefix.strip("/")
    if not prefix:
        return ""
    if any(part in {".", ".."} for part in prefix.split("/")):
        raise ValueError("S3 prefix cannot contain '.' or '..'")
    return f"{prefix}/"


def combine_s3_prefix(base_prefix: str, dataset_prefix: str) -> str:
    """Combine a base prefix and dataset prefix into one normalized S3 prefix."""
    base = normalize_prefix(base_prefix)
    dataset = normalize_prefix(dataset_prefix)
    return f"{base}{dataset}"


def relative_s3_path(key: str, prefix: str) -> Path:
    """Convert an S3 key beneath a prefix to a safe local relative path."""
    if not key.startswith(prefix):
        raise ValueError(f"S3 key '{key}' does not start with prefix '{prefix}'")

    relative_key = key[len(prefix) :]
    parts = [part for part in relative_key.split("/") if part]
    if not parts or any(part in {".", ".."} for part in parts):
        raise ValueError(f"S3 key '{key}' cannot be mapped to a local path")
    return Path(*parts)


def write_metadata(
    output_path: Path,
    bucket: str,
    key: str,
    object_details: dict[str, Any],
    ingested_at: str,
) -> None:
    """Write a sidecar manifest for an exact S3 object copy."""
    metadata = _metadata_payload(bucket, key, object_details, ingested_at)
    metadata_path = output_path.with_suffix(".metadata.json")
    temp_path = metadata_path.with_name(metadata_path.name + ".tmp")

    try:
        temp_path.write_text(json.dumps(metadata, indent=2), encoding="utf-8")
        temp_path.replace(metadata_path)
    finally:
        temp_path.unlink(missing_ok=True)


def _metadata_payload(
    bucket: str,
    key: str,
    object_details: dict[str, Any],
    ingested_at: str,
) -> dict[str, Any]:
    return {
        "_ingested_at": ingested_at,
        "_source_system": "aws_s3",
        "_source_bucket": bucket,
        "_source_key": key,
        "_source_etag": object_details.get("ETag"),
        "_source_size": object_details.get("Size"),
        "_source_last_modified": (
            object_details["LastModified"].isoformat()
            if object_details.get("LastModified")
            else None
        ),
    }


def is_current_object(
    output_path: Path,
    bucket: str,
    key: str,
    object_details: dict[str, Any],
) -> bool:
    """Check whether a local exact copy already matches the S3 object."""
    metadata_path = output_path.with_suffix(".metadata.json")
    if not output_path.exists() or not metadata_path.exists():
        return False

    metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
    if metadata.get("_source_bucket") != bucket or metadata.get("_source_key") != key:
        return False

    source_etag = object_details.get("ETag")
    if source_etag is not None:
        return metadata.get("_source_etag") == source_etag

    return metadata.get("_source_size") == object_details.get("Size")


def extract_s3_prefix(
    s3_client: Any,
    bucket: str,
    source_prefix: str,
    dataset_name: str,
    output_dir: Path | None,
    landing_writer: Any | None = None,
) -> int:
    """Copy Parquet objects to ADLS, or stage locally for standalone CLI use."""
    if landing_writer is None and output_dir is None:
        raise ValueError("output_dir is required when no ADLS landing writer is set")
    prefix = normalize_prefix(source_prefix)
    ingested_at = datetime.now(UTC).isoformat()
    paginator = s3_client.get_paginator("list_objects_v2")
    downloaded = 0

    for page in paginator.paginate(Bucket=bucket, Prefix=prefix):
        for object_details in page.get("Contents", []):
            key = object_details["Key"]
            if key.endswith("/") or not key.lower().endswith(".parquet"):
                continue

            relative_path = relative_s3_path(key, prefix)
            relative_object_path = Path(dataset_name) / relative_path
            metadata_relative_path = relative_object_path.with_suffix(
                ".metadata.json"
            )

            if landing_writer is not None:
                saved_metadata = landing_writer.read_json(
                    metadata_relative_path.as_posix()
                )
                source_etag = object_details.get("ETag")
                same_source = (
                    saved_metadata is not None
                    and saved_metadata.get("_source_bucket") == bucket
                    and saved_metadata.get("_source_key") == key
                    and saved_metadata.get("_adls_path")
                    and (
                        saved_metadata.get("_source_etag") == source_etag
                        if source_etag is not None
                        else saved_metadata.get("_source_size")
                        == object_details.get("Size")
                    )
                )
                if same_source:
                    landing_writer.record_existing(
                        relative_object_path.as_posix(),
                        physical_path=saved_metadata["_adls_path"],
                    )
                    landing_writer.record_existing(
                        metadata_relative_path.as_posix(),
                        is_data_file=False,
                    )
                    continue

                response = s3_client.get_object(Bucket=bucket, Key=key)
                try:
                    object_content = response["Body"].read()
                finally:
                    response["Body"].close()
                physical_path = landing_writer.write_bytes(
                    relative_object_path.as_posix(),
                    object_content,
                )
                metadata = _metadata_payload(
                    bucket,
                    key,
                    object_details,
                    ingested_at,
                )
                metadata["_adls_path"] = physical_path
                metadata["_sha256"] = hashlib.sha256(object_content).hexdigest()
                landing_writer.write_pointer(
                    metadata_relative_path.as_posix(),
                    json.dumps(metadata, indent=2).encode("utf-8"),
                )
                downloaded += 1
                continue

            assert output_dir is not None
            output_path = output_dir / "s3" / dataset_name / relative_path
            output_path.parent.mkdir(parents=True, exist_ok=True)
            if is_current_object(output_path, bucket, key, object_details):
                continue

            temp_path = output_path.with_name(output_path.name + ".tmp")

            try:
                with temp_path.open("wb") as target:
                    s3_client.download_fileobj(bucket, key, target)
                temp_path.replace(output_path)
            finally:
                temp_path.unlink(missing_ok=True)

            write_metadata(
                output_path,
                bucket,
                key,
                object_details,
                ingested_at,
            )
            downloaded += 1

    return downloaded


def main(landing_writer: Any | None = None) -> None:
    if not S3_BUCKET:
        raise ValueError("AWS_S3_BUCKET is required")

    output_dir = (
        Path(os.getenv("LOCAL_LANDING_DIR", "/tmp/cdebite_landing"))
        if landing_writer is None
        else None
    )
    s3_client = boto3.Session(region_name=AWS_REGION).client("s3")
    datasets = {
        "app_events": combine_s3_prefix(S3_BASE_PREFIX, S3_EVENTS_PREFIX),
        "driver_gps_pings": combine_s3_prefix(S3_BASE_PREFIX, S3_GPS_PREFIX),
    }

    for dataset_name, prefix in datasets.items():
        count = extract_s3_prefix(
            s3_client,
            S3_BUCKET,
            prefix,
            dataset_name,
            output_dir,
            landing_writer=landing_writer,
        )
        logger.info(
            "Downloaded S3 extract dataset=%s objects=%d bucket=%s prefix=%s",
            dataset_name,
            count,
            S3_BUCKET,
            prefix,
        )


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)
    main()
