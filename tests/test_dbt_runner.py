from unittest.mock import Mock

import pytest

from ingestion.dbt_runner import build_command, run_dbt_build


def test_build_command_uses_explicit_directories_and_target() -> None:
    command = build_command("/project", "/profiles", "dev")

    assert command == [
        "dbt",
        "build",
        "--project-dir",
        "/project",
        "--profiles-dir",
        "/profiles",
        "--target",
        "dev",
    ]


def test_service_target_requires_databricks_connection_environment(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    for name in ("DATABRICKS_HOST", "DATABRICKS_HTTP_PATH", "DATABRICKS_TOKEN"):
        monkeypatch.delenv(name, raising=False)

    with pytest.raises(ValueError, match="DATABRICKS_HOST"):
        build_command("/project", "/profiles", "service")


def test_run_dbt_build_executes_without_shell_or_logging_credentials(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("DATABRICKS_HOST", "workspace.example")
    monkeypatch.setenv("DATABRICKS_HTTP_PATH", "/sql/warehouse/example")
    monkeypatch.setenv("DATABRICKS_TOKEN", "test-token")
    runner = Mock()

    run_dbt_build("/project", "/profiles", "service", runner=runner)

    runner.assert_called_once_with(
        [
            "dbt",
            "build",
            "--project-dir",
            "/project",
            "--profiles-dir",
            "/profiles",
            "--target",
            "service",
        ],
        check=True,
    )
