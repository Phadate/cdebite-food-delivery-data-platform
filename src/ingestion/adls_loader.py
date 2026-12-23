import hashlib
import json
import re
from datetime import UTC, datetime
from io import BytesIO
from pathlib import Path
from typing import Any

from azure.core.exceptions import ResourceExistsError, ResourceNotFoundError
from azure.identity import DefaultAzureCredential
from azure.storage.filedatalake import DataLakeServiceClient

from ingestion.config import get_required_env

SOURCE_NAMES = {"postgres", "s3", "google_sheets"}
POSTGRES_WATERMARK_PATH = "_state/postgres_watermarks.json"


def get_file_system_client(container_name: str) -> Any:
    """Return a Data Lake file-system client for one container."""
    account_name = get_required_env("AZURE_STORAGE_ACCOUNT_NAME")
    account_url = f"https://{account_name}.dfs.core.windows.net"

    service_client = DataLakeServiceClient(
        account_url=account_url,
        credential=DefaultAzureCredential(),
    )
    return service_client.get_file_system_client(container_name)


def _remote_sha256(file_client: Any) -> str:
    digest = hashlib.sha256()
    for chunk in file_client.download_file().chunks():
        digest.update(chunk)
    return digest.hexdigest()


def _ensure_parent_directories(file_system_client: Any, file_path: str) -> None:
    current_path = ""
    parent_parts = Path(file_path).parent.parts
    for part in parent_parts:
        current_path = f"{current_path}/{part}" if current_path else part
        try:
            file_system_client.create_directory(current_path)
        except ResourceExistsError:
            continue


def _upload_immutable(
    file_system_client: Any,
    destination_path: str,
    local_path: Path,
    digest: str,
) -> str:
    """Keep matching remote content and version changed content without replacement."""
    file_client = file_system_client.get_file_client(destination_path)
    try:
        existing_digest = _remote_sha256(file_client)
    except ResourceNotFoundError:
        _ensure_parent_directories(file_system_client, destination_path)
        with local_path.open("rb") as stream:
            file_client.upload_data(stream, overwrite=True)
        return destination_path
    else:
        if existing_digest == digest:
            return destination_path

    path = Path(destination_path)
    versioned_path = (
        f"{path.with_suffix('')}.sha256={digest[:16]}{path.suffix}"
    )
    versioned_client = file_system_client.get_file_client(versioned_path)
    try:
        existing_digest = _remote_sha256(versioned_client)
    except ResourceNotFoundError:
        _ensure_parent_directories(file_system_client, versioned_path)
        with local_path.open("rb") as stream:
            versioned_client.upload_data(stream, overwrite=True)
        return versioned_path
    if existing_digest != digest:
        raise RuntimeError(
            f"Checksum collision at immutable ADLS path: {versioned_path}"
        )
    return versioned_path


def upload_source(
    source_name: str,
    local_root: Path,
    container_name: str,
    run_id: str | None = None,
) -> int:
    """Upload a source's Parquet files and optionally write a run manifest."""
    if source_name not in SOURCE_NAMES:
        raise ValueError(f"Unsupported source name: {source_name}")

    source_dir = local_root / source_name
    if not source_dir.exists():
        raise FileNotFoundError(f"Source directory does not exist: {source_dir}")

    file_system_client = get_file_system_client(container_name)
    uploaded = 0
    total_size_bytes = 0
    manifest_files: list[dict[str, str | int]] = []

    parquet_paths = sorted(source_dir.rglob("*.parquet"))
    if source_name == "postgres" and run_id is not None:
        safe_run_id = re.sub(r"[^A-Za-z0-9_.=-]", "_", run_id)
        current_batch = f"batch_id={safe_run_id}"
        parquet_paths = [
            path for path in parquet_paths if current_batch in path.parts
        ]

    for local_path in parquet_paths:
        relative_path = local_path.relative_to(source_dir).as_posix()
        destination_file_path = f"{source_name}/{relative_path}"

        digest = hashlib.sha256()
        size = 0
        with local_path.open("rb") as stream:
            for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                digest.update(chunk)
                size += len(chunk)
        physical_path = _upload_immutable(
            file_system_client,
            destination_file_path,
            local_path,
            digest.hexdigest(),
        )
        manifest_files.append(
            {
                "path": physical_path,
                "source_path": destination_file_path,
                "size_bytes": size,
                "sha256": digest.hexdigest(),
            }
        )
        if source_name == "s3":
            metadata_path = local_path.with_suffix(".metadata.json")
            if metadata_path.is_file():
                metadata_relative = metadata_path.relative_to(source_dir).as_posix()
                metadata_digest = hashlib.sha256(
                    metadata_path.read_bytes()
                ).hexdigest()
                physical_metadata_path = _upload_immutable(
                    file_system_client,
                    f"{source_name}/{metadata_relative}",
                    metadata_path,
                    metadata_digest,
                )
                manifest_files.append(
                    {
                        "path": physical_metadata_path,
                        "source_path": f"{source_name}/{metadata_relative}",
                        "size_bytes": metadata_path.stat().st_size,
                        "sha256": metadata_digest,
                    }
                )
        total_size_bytes += size
        uploaded += 1

    if run_id is not None:
        safe_run_id = re.sub(r"[^A-Za-z0-9_.=-]", "_", run_id)
        manifest = {
            "schema_version": 1,
            "run_id": run_id,
            "source": source_name,
            "container": container_name,
            "created_at_utc": datetime.now(UTC).isoformat(),
            "file_count": uploaded,
            "total_size_bytes": total_size_bytes,
            "files": manifest_files,
        }
        manifest_path = f"_manifests/{safe_run_id}/{source_name}.json"
        _ensure_parent_directories(file_system_client, manifest_path)
        manifest_client = file_system_client.get_file_client(manifest_path)
        manifest_client.upload_data(
            BytesIO(json.dumps(manifest, indent=2).encode("utf-8")),
            overwrite=True,
        )

    return uploaded


def load_postgres_watermarks(container_name: str) -> dict[str, str]:
    """Load committed PostgreSQL watermarks from ADLS, or return an empty state."""
    file_system_client = get_file_system_client(container_name)
    file_client = file_system_client.get_file_client(
        POSTGRES_WATERMARK_PATH
    )
    try:
        raw_state = file_client.download_file().readall()
    except ResourceNotFoundError:
        return {}

    state = json.loads(raw_state)
    if not isinstance(state, dict) or not all(
        isinstance(key, str) and isinstance(value, str)
        for key, value in state.items()
    ):
        raise ValueError("PostgreSQL watermark state must map table names to strings")
    return state


def save_postgres_watermarks(
    container_name: str,
    watermarks: dict[str, str],
) -> None:
    """Persist PostgreSQL watermarks after the corresponding files are uploaded."""
    file_system_client = get_file_system_client(container_name)
    _ensure_parent_directories(
        file_system_client,
        POSTGRES_WATERMARK_PATH,
    )
    file_client = file_system_client.get_file_client(POSTGRES_WATERMARK_PATH)
    file_client.upload_data(
        BytesIO(json.dumps(watermarks, indent=2).encode("utf-8")),
        overwrite=True,
    )


def main() -> None:
    """Upload all three source families to the landing container."""
    container_name = get_required_env("AZURE_STORAGE_CONTAINER_LANDING")
    local_root = Path(get_required_env("LOCAL_LANDING_DIR"))

    for source_name in sorted(SOURCE_NAMES):
        uploaded_count = upload_source(
            source_name,
            local_root,
            container_name,
        )
        print(
            f"Uploaded {uploaded_count} files from source "
            f"'{source_name}' to container '{container_name}'."
        )

if __name__ == "__main__":
    main()
