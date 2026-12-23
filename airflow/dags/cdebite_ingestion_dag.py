from datetime import UTC, datetime
from pathlib import Path

from airflow.sdk import dag, get_current_context, task

from ingestion import (
    adls_loader,
    dbt_runner,
    gsheets_extractor,
    postgres_extractor,
    s3_extractor,
)
from ingestion.config import (
    AZURE_STORAGE_CONTAINER_LANDING,
    LOCAL_LANDING_DIR,
    get_required_env,
)


@task
def extract_postgres_data() -> dict[str, str]:
    context = get_current_context()
    container_name = AZURE_STORAGE_CONTAINER_LANDING or get_required_env(
        "AZURE_STORAGE_CONTAINER_LANDING"
    )
    watermarks = adls_loader.load_postgres_watermarks(container_name)
    if not watermarks:
        baseline = postgres_extractor.get_local_watermarks(Path(LOCAL_LANDING_DIR))
        if set(baseline) == set(postgres_extractor.WATERMARK_COLUMNS):
            watermarks = baseline
            adls_loader.save_postgres_watermarks(container_name, watermarks)
    return postgres_extractor.main(
        watermarks=watermarks,
        batch_id=context["run_id"],
    )

@task
def extract_s3_data() -> None:
    s3_extractor.main()

@task
def extract_google_sheets_data() -> None:
    gsheets_extractor.main()

@task
def upload_to_adls(
    source_name: str,
    postgres_watermarks: dict[str, str] | None = None,
) -> None:
    """
    Upload data from the specified source to Azure Data Lake Storage (ADLS).

    Args:
        source_name (str): The name of the source to upload data from.
    """
    context = get_current_context()
    container_name = AZURE_STORAGE_CONTAINER_LANDING or get_required_env(
        "AZURE_STORAGE_CONTAINER_LANDING"
    )
    counter = adls_loader.upload_source(
        source_name=source_name,
        local_root=Path(LOCAL_LANDING_DIR),
        container_name=container_name,
        run_id=context["run_id"],
    )
    print(
        f"Uploaded {counter} files from source: {source_name}; "
        f"run_id={context['run_id']}"
    )
    if source_name == "postgres" and postgres_watermarks is not None:
        adls_loader.save_postgres_watermarks(
            container_name,
            postgres_watermarks,
        )


@task
def run_dbt_build() -> None:
    """Build Bronze Delta and Silver staging models after all source uploads."""
    dbt_runner.run_dbt_build()

@dag(
    dag_id="cdebite_ingestion",
    schedule="@daily",
    start_date=datetime(2026, 12, 21, tzinfo=UTC),
    catchup=False,
    max_active_runs=1,
    tags=["cdebite", "ingestion"],
)
def cdebite_ingestion_dag() -> None:
    """
    DAG for ingesting data from various sources and uploading it to Azure Data Lake Storage (ADLS).
    """
    pg = extract_postgres_data()
    s3 = extract_s3_data()
    gsheets = extract_google_sheets_data()

    postgres_upload = upload_to_adls("postgres", pg)
    s3_upload = upload_to_adls("s3")
    sheets_upload = upload_to_adls("google_sheets")
    s3 >> s3_upload
    gsheets >> sheets_upload
    [postgres_upload, s3_upload, sheets_upload] >> run_dbt_build()

cdebite_ingestion_dag()
