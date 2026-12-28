import json
import os
from html import escape
from pathlib import Path
from typing import Any

import pendulum
from airflow.providers.smtp.hooks.smtp import SmtpHook
from airflow.sdk import Variable, dag, get_current_context, task

from ingestion import (
    adls_loader,
    dbt_runner,
    gsheets_extractor,
    postgres_extractor,
    s3_extractor,
)
from ingestion.aws_credentials import configure_aws_credentials
from ingestion.config import (
    AZURE_STORAGE_CONTAINER_LANDING,
    get_required_env,
)

EMAIL_NOTIFICATIONS_ENABLED = (
    os.getenv("AIRFLOW_RUN_EMAIL_NOTIFICATIONS", "false").lower() == "true"
)

DAG_DEFAULT_ARGS = {
    "retries": 2,
    "retry_delay": pendulum.duration(minutes=5),
    "retry_exponential_backoff": True,
    "max_retry_delay": pendulum.duration(minutes=30),
    "execution_timeout": pendulum.duration(hours=2),
}


def _email_dag_run_status(context: dict[str, Any], status: str) -> None:
    dag_run = context["dag_run"]
    dag_id = str(dag_run.dag_id)
    run_id = str(dag_run.run_id)
    task_instance = context.get("task_instance")
    failed_task = (
        str(task_instance.task_id)
        if status == "FAILED" and task_instance is not None
        else ""
    )
    log_url = getattr(task_instance, "log_url", "") if task_instance else ""

    recipient = Variable.get("alert_email_to")
    sender = Variable.get("alert_email_from")
    task_line = f"<p>Failed task: {escape(failed_task)}</p>" if failed_task else ""
    logs_line = (
        f'<p><a href="{escape(str(log_url), quote=True)}">Open task logs</a></p>'
        if log_url
        else ""
    )
    subject = f"[CDEBite Airflow] {status}: {dag_id} ({run_id})"
    body = (
        f"<p>DAG <strong>{escape(dag_id)}</strong> finished with status "
        f"<strong>{status}</strong>.</p>"
        f"<p>Run: {escape(run_id)}</p>{task_line}{logs_line}"
    )

    email_auth_type = os.getenv("AIRFLOW_EMAIL_AUTH_TYPE", "basic").lower()
    if email_auth_type not in {"basic", "oauth2"}:
        raise ValueError("AIRFLOW_EMAIL_AUTH_TYPE must be 'basic' or 'oauth2'")

    with SmtpHook(
        smtp_conn_id="smtp_default",
        auth_type=email_auth_type,
    ) as smtp:
        smtp.send_email_smtp(
            to=recipient,
            from_email=sender,
            subject=subject,
            html_content=body,
        )


def notify_dag_run_success(context: dict[str, Any]) -> None:
    _email_dag_run_status(context, "SUCCEEDED")


def notify_dag_run_failure(context: dict[str, Any]) -> None:
    _email_dag_run_status(context, "FAILED")


def _configure_aws_credentials_from_key_vault() -> None:
    """Load the AWS credential JSON Airflow Variable into boto3's env chain."""
    credential_payload = Variable.get("aws_credentials")
    credentials = json.loads(credential_payload)
    if not isinstance(credentials, dict):
        raise TypeError("The aws_credentials Key Vault value must be a JSON object")
    configure_aws_credentials(credentials)


@task
def extract_postgres_data() -> dict[str, str]:
    _configure_aws_credentials_from_key_vault()
    context = get_current_context()
    container_name = AZURE_STORAGE_CONTAINER_LANDING or get_required_env(
        "AZURE_STORAGE_CONTAINER_LANDING"
    )
    watermarks = adls_loader.load_postgres_watermarks(container_name)
    if not watermarks:
        baseline = postgres_extractor.get_local_watermarks(Path)
        if set(baseline) == set(postgres_extractor.WATERMARK_COLUMNS):
            watermarks = baseline
            adls_loader.save_postgres_watermarks(container_name, watermarks)
    writer = adls_loader.LandingWriter(
        container_name=container_name,
        source_name="postgres",
        run_id=context["run_id"],
    )
    new_watermarks = postgres_extractor.main(
        watermarks=watermarks,
        batch_id=context["run_id"],
        landing_writer=writer,
    )
    writer.commit()
    adls_loader.save_postgres_watermarks(container_name, new_watermarks)
    return new_watermarks


@task
def extract_s3_data() -> None:
    _configure_aws_credentials_from_key_vault()
    context = get_current_context()
    container_name = AZURE_STORAGE_CONTAINER_LANDING or get_required_env(
        "AZURE_STORAGE_CONTAINER_LANDING"
    )
    writer = adls_loader.LandingWriter(
        container_name=container_name,
        source_name="s3",
        run_id=context["run_id"],
    )
    s3_extractor.main(landing_writer=writer)
    writer.commit()


@task
def extract_google_sheets_data() -> None:
    context = get_current_context()
    container_name = AZURE_STORAGE_CONTAINER_LANDING or get_required_env(
        "AZURE_STORAGE_CONTAINER_LANDING"
    )
    writer = adls_loader.LandingWriter(
        container_name=container_name,
        source_name="google_sheets",
        run_id=context["run_id"],
    )
    gsheets_extractor.main(landing_writer=writer)
    writer.commit()


@task
def run_dbt_build() -> None:
    """Build dbt models after all source landing writes and manifests commit."""
    target = os.getenv("DBT_TARGET", "prod")
    if target in dbt_runner.SERVICE_OAUTH_TARGETS:
        client_id = Variable.get("databricks_client_id")
        client_secret = Variable.get("databricks_client_secret")
        dbt_runner.run_dbt_build(
            target=target,
            databricks_client_id=client_id,
            databricks_client_secret=client_secret,
        )
    else:
        dbt_runner.run_dbt_build(target=target)


@dag(
    dag_id="cdebite_ingestion",
    schedule="0 9 * * *",
    start_date=pendulum.datetime(2026, 12, 21, tz="Europe/Lisbon"),
    catchup=False,
    max_active_runs=1,
    default_args=DAG_DEFAULT_ARGS,
    on_success_callback=(
        notify_dag_run_success if EMAIL_NOTIFICATIONS_ENABLED else None
    ),
    on_failure_callback=(
        notify_dag_run_failure if EMAIL_NOTIFICATIONS_ENABLED else None
    ),
    tags=["cdebite", "ingestion"],
)
def cdebite_ingestion_dag() -> None:
    """
    DAG for ingesting data from various sources and uploading it to Azure Data Lake Storage (ADLS).
    """
    postgres = extract_postgres_data()
    s3 = extract_s3_data()
    gsheets = extract_google_sheets_data()

    [postgres, s3, gsheets] >> run_dbt_build()


cdebite_ingestion_dag()
