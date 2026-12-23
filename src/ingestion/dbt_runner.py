import os
import subprocess
from collections.abc import Callable, Sequence

REQUIRED_SERVICE_PROFILE_ENV = (
    "DATABRICKS_HOST",
    "DATABRICKS_HTTP_PATH",
    "DATABRICKS_TOKEN",
)


def build_command(
    project_dir: str,
    profiles_dir: str,
    target: str,
) -> list[str]:
    """Build a shell-free dbt build command for an explicit profile target."""
    if target == "service":
        missing = [
            name for name in REQUIRED_SERVICE_PROFILE_ENV if not os.getenv(name)
        ]
        if missing:
            raise ValueError(
                "dbt service profile is missing required environment variables: "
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
    runner: Callable[..., object] = subprocess.run,
) -> None:
    """Run the Bronze/Silver dbt build after all source uploads complete."""
    resolved_project_dir = (
        project_dir or os.getenv("DBT_PROJECT_DIR") or "/opt/airflow/dbt"
    )
    resolved_profiles_dir = (
        profiles_dir or os.getenv("DBT_PROFILES_DIR") or resolved_project_dir
    )
    resolved_target = target or os.getenv("DBT_TARGET") or "service"
    command: Sequence[str] = build_command(
        resolved_project_dir,
        resolved_profiles_dir,
        resolved_target,
    )
    runner(command, check=True)
