import json
from pathlib import Path

from azure.core.exceptions import ResourceExistsError, ResourceNotFoundError

from ingestion import adls_loader


class FakeFileClient:
    def __init__(self, path: str, file_system: "FakeFileSystemClient") -> None:
        self.path = path
        self.file_system = file_system

    def get_file_properties(self) -> None:
        if self.path not in self.file_system.contents:
            raise ResourceNotFoundError("file not found")

    def download_file(self) -> "FakeFileDownload":
        if self.path not in self.file_system.contents:
            raise ResourceNotFoundError("file not found")
        return FakeFileDownload(self.file_system.contents[self.path])

    def upload_data(self, stream, overwrite: bool) -> None:
        if self.path in self.file_system.contents and not overwrite:
            raise ResourceExistsError("file exists")
        data = stream.read()
        self.file_system.contents[self.path] = data
        self.file_system.uploads.append((self.path, data))


class FakeFileDownload:
    def __init__(self, data: bytes) -> None:
        self.data = data

    def chunks(self) -> list[bytes]:
        return [self.data]


class FakeFileSystemClient:
    def __init__(self) -> None:
        self.uploads: list[tuple[str, bytes]] = []
        self.contents: dict[str, bytes] = {}
        self.directories: set[str] = set()

    def create_directory(self, path: str) -> None:
        if path in self.directories:
            raise ResourceExistsError("directory exists")
        self.directories.add(path)

    def get_file_client(self, path: str) -> FakeFileClient:
        return FakeFileClient(path, self)


class FakeStateFileClient:
    def __init__(self, path: str) -> None:
        self.path = path
        self.uploaded: bytes | None = None
        self.missing = False

    def upload_data(self, stream, overwrite: bool) -> None:
        assert overwrite is True
        self.uploaded = stream.read()

    def download_file(self) -> "FakeStateFileClient":
        if self.missing:
            raise ResourceNotFoundError("state file not found")
        return self

    def readall(self) -> bytes:
        if self.uploaded is None:
            raise ResourceNotFoundError("state file not found")
        return self.uploaded


class FakeStateFileSystemClient:
    def __init__(self, file_client: FakeStateFileClient) -> None:
        self.file_client = file_client

    def get_file_client(self, path: str) -> FakeStateFileClient:
        assert path == adls_loader.POSTGRES_WATERMARK_PATH
        return self.file_client

    def create_directory(self, _: str) -> None:
        return None


def test_upload_source_preserves_source_and_partition_paths(
    tmp_path: Path,
    monkeypatch,
) -> None:
    source_dir = tmp_path / "postgres" / "users" / "ingest_date=2026-12-21"
    source_dir.mkdir(parents=True)
    (source_dir / "part-00000.parquet").write_bytes(b"PARQUET")

    file_system = FakeFileSystemClient()
    monkeypatch.setattr(
        adls_loader,
        "get_file_system_client",
        lambda _: file_system,
    )

    count = adls_loader.upload_source(
        "postgres",
        tmp_path,
        "landing",
    )

    assert count == 1
    assert file_system.uploads == [
        (
            "postgres/users/ingest_date=2026-12-21/part-00000.parquet",
            b"PARQUET",
        )
    ]


def test_upload_source_keeps_existing_file_and_versions_changed_content(
    tmp_path: Path,
    monkeypatch,
) -> None:
    source_dir = tmp_path / "s3" / "app_events"
    source_dir.mkdir(parents=True)
    (source_dir / "part-00000.parquet").write_bytes(b"new data")

    file_system = FakeFileSystemClient()
    original_path = "s3/app_events/part-00000.parquet"
    file_system.contents[original_path] = b"old data"
    monkeypatch.setattr(
        adls_loader,
        "get_file_system_client",
        lambda _: file_system,
    )

    count = adls_loader.upload_source("s3", tmp_path, "landing")

    assert count == 1
    assert file_system.contents[original_path] == b"old data"
    assert len(file_system.uploads) == 1
    version_path, version_data = file_system.uploads[0]
    assert version_path.startswith(
        "s3/app_events/part-00000.sha256="
    )
    assert version_path.endswith(".parquet")
    assert version_data == b"new data"


def test_upload_source_creates_new_batch_parent_directories(
    tmp_path: Path,
    monkeypatch,
) -> None:
    source_dir = tmp_path / "postgres" / "orders" / "ingest_date=2026-12-22" / "batch_id=run-1"
    source_dir.mkdir(parents=True)
    (source_dir / "part-00000.parquet").write_bytes(b"new batch")

    file_system = FakeFileSystemClient()
    monkeypatch.setattr(
        adls_loader,
        "get_file_system_client",
        lambda _: file_system,
    )

    count = adls_loader.upload_source("postgres", tmp_path, "landing")

    assert count == 1
    assert "postgres/orders/ingest_date=2026-12-22/batch_id=run-1" in (
        file_system.directories
    )


def test_postgres_upload_includes_only_current_run_batch(
    tmp_path: Path,
    monkeypatch,
) -> None:
    for batch_id, content in (("current-run", b"new"), ("failed-run", b"old")):
        source_dir = (
            tmp_path
            / "postgres"
            / "orders"
            / "ingest_date=2026-12-22"
            / f"batch_id={batch_id}"
        )
        source_dir.mkdir(parents=True)
        (source_dir / "part-00000.parquet").write_bytes(content)

    file_system = FakeFileSystemClient()
    monkeypatch.setattr(
        adls_loader,
        "get_file_system_client",
        lambda _: file_system,
    )

    count = adls_loader.upload_source(
        "postgres",
        tmp_path,
        "landing",
        run_id="current-run",
    )

    assert count == 1
    assert [
        path for path, _ in file_system.uploads if not path.startswith("_manifests/")
    ] == [
        (
            "postgres/orders/ingest_date=2026-12-22/"
            "batch_id=current-run/part-00000.parquet"
        )
    ]


def test_upload_source_writes_run_manifest_with_file_checksum(
    tmp_path: Path,
    monkeypatch,
) -> None:
    source_dir = tmp_path / "s3" / "app_events" / "part=2026-12-21"
    source_dir.mkdir(parents=True)
    (source_dir / "part-00000.parquet").write_bytes(b"PARQUET")

    file_system = FakeFileSystemClient()
    monkeypatch.setattr(
        adls_loader,
        "get_file_system_client",
        lambda _: file_system,
    )

    count = adls_loader.upload_source(
        "s3",
        tmp_path,
        "landing",
        run_id="manual__2026-12-22T12:00:00+00:00",
    )

    assert count == 1
    manifest_path, manifest_bytes = file_system.uploads[-1]
    assert manifest_path == (
        "_manifests/manual__2026-12-22T12_00_00_00_00/s3.json"
    )
    manifest = json.loads(manifest_bytes)
    assert manifest["run_id"] == "manual__2026-12-22T12:00:00+00:00"
    assert manifest["source"] == "s3"
    assert manifest["file_count"] == 1
    assert manifest["total_size_bytes"] == 7
    assert manifest["files"] == [
        {
            "path": "s3/app_events/part=2026-12-21/part-00000.parquet",
            "source_path": "s3/app_events/part=2026-12-21/part-00000.parquet",
            "size_bytes": 7,
            "sha256": "ac59f8cc5c4ca3c51f6975a04cedc2bb545a012deb5a94ee16eee789d04098d3",
        }
    ]


def test_postgres_watermarks_round_trip_through_adls_state_file(
    monkeypatch,
) -> None:
    file_client = FakeStateFileClient(adls_loader.POSTGRES_WATERMARK_PATH)
    file_system = FakeStateFileSystemClient(file_client)
    monkeypatch.setattr(
        adls_loader,
        "get_file_system_client",
        lambda _: file_system,
    )

    assert adls_loader.load_postgres_watermarks("landing") == {}
    state = {"orders": "2026-12-22T13:00:00+00:00"}
    adls_loader.save_postgres_watermarks("landing", state)

    assert json.loads(file_client.uploaded or b"{}") == state
    assert adls_loader.load_postgres_watermarks("landing") == state
