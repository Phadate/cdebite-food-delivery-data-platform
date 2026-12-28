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


def test_service_target_requires_service_principal_oauth_environment(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    for name in (
        "DATABRICKS_HOST",
        "DATABRICKS_HTTP_PATH",
        "DATABRICKS_CLIENT_ID",
        "DATABRICKS_CLIENT_SECRET",
    ):
        monkeypatch.delenv(name, raising=False)

    with pytest.raises(ValueError, match="DATABRICKS_HOST"):
        build_command("/project", "/profiles", "prod")


def test_run_dbt_build_executes_without_shell_or_logging_credentials(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("DATABRICKS_HOST", "workspace.example")
    monkeypatch.setenv("DATABRICKS_HTTP_PATH", "/sql/warehouse/example")
    monkeypatch.delenv("DATABRICKS_CLIENT_ID", raising=False)
    monkeypatch.delenv("DATABRICKS_CLIENT_SECRET", raising=False)
    runner = Mock()

    run_dbt_build(
        "/project",
        "/profiles",
        "prod",
        databricks_client_id="test-app-id",
        databricks_client_secret="test-app-secret",
        runner=runner,
    )

    call_args = runner.call_args
    assert call_args.args[0] == [
        "dbt",
        "build",
        "--project-dir",
        "/project",
        "--profiles-dir",
        "/profiles",
        "--target",
        "prod",
    ]
    assert call_args.kwargs["check"] is True
    assert call_args.kwargs["env"]["DATABRICKS_CLIENT_ID"] == "test-app-id"
    assert call_args.kwargs["env"]["DATABRICKS_CLIENT_SECRET"] == "test-app-secret"
