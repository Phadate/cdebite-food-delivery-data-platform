import os
import subprocess
from collections.abc import Callable, Mapping, Sequence

REQUIRED_SERVICE_OAUTH_ENV = (
    "DATABRICKS_HOST",
    "DATABRICKS_HTTP_PATH",
    "DATABRICKS_CLIENT_ID",
    "DATABRICKS_CLIENT_SECRET",
)
SERVICE_OAUTH_TARGETS = {"test", "prod"}


def build_command(
    project_dir: str,
    profiles_dir: str,
    target: str,
    environment: Mapping[str, str] | None = None,
) -> list[str]:
    """Build a shell-free dbt build command for an explicit profile target."""
    resolved_environment = environment or os.environ
    if target in SERVICE_OAUTH_TARGETS:
        missing = [
            name
            for name in REQUIRED_SERVICE_OAUTH_ENV
            if not resolved_environment.get(name)
        ]
        if missing:
            raise ValueError(
                f"dbt {target} profile is missing required service principal OAuth environment variables: "
                + ", ".join(missing)
            )

    return [
        "dbt",
        "build",
        "--project-dir",
        project_dir,
        "--profiles-dir",
        profiles_dir,
        "--target",
        target,
    ]


def run_dbt_build(
    project_dir: str | None = None,
    profiles_dir: str | None = None,
    target: str | None = None,
    databricks_client_id: str | None = None,
    databricks_client_secret: str | None = None,
    runner: Callable[..., object] = subprocess.run,
) -> None:
    """Run the dbt medallion build after all source uploads complete."""
    resolved_project_dir = (
        project_dir or os.getenv("DBT_PROJECT_DIR") or "/opt/airflow/dbt"
    )
    resolved_profiles_dir = (
        profiles_dir or os.getenv("DBT_PROFILES_DIR") or resolved_project_dir
    )
    resolved_target = target or os.getenv("DBT_TARGET") or "prod"
    child_environment = os.environ.copy()
    if databricks_client_id is not None:
        child_environment["DATABRICKS_CLIENT_ID"] = databricks_client_id
    if databricks_client_secret is not None:
        child_environment["DATABRICKS_CLIENT_SECRET"] = databricks_client_secret
    command: Sequence[str] = build_command(
        resolved_project_dir,
        resolved_profiles_dir,
        resolved_target,
        environment=child_environment,
    )
    runner(command, check=True, env=child_environment)
