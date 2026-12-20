import json
from datetime import UTC, date, datetime
from pathlib import Path

import pandas as pd
import pyarrow as pa
import pyarrow.parquet as pq
from azure.identity import DefaultAzureCredential
from azure.keyvault.secrets import SecretClient
from google.oauth2 import service_account
from googleapiclient.discovery import build

from ingestion.config import (
    AZURE_GOOGLE_SERVICE_ACCOUNT_SECRET_NAME,
    AZURE_KEY_VAULT_URL,
    GOOGLE_SPREADSHEET_IDS,
    LOCAL_LANDING_DIR,
    SCOPES,
)

SPREADSHEET_SOURCES = {
    "courier_shifts_incentives": "Sheet1",
    "support_refunds_disputes": "Sheet1",
    "restaurant_commission_contracts": "Sheet1",
    "marketing_campaigns_promos": "Sheet1",
}


def rows_to_dataframe(rows: list) -> pd.DataFrame:
    """Convert Sheets API rows into a Parquet-safe pandas DataFrame."""
    if not rows:
        return pd.DataFrame()
    if len(rows) == 1:
        return pd.DataFrame(columns=rows[0])

    headers = rows[0]
    data = rows[1:]

    max_cols = max(len(headers), max(len(row) for row in data))
    if len(headers) < max_cols:
        headers = headers + [
            f"unnamed_{index}" for index in range(len(headers), max_cols)
        ]

    df = pd.DataFrame(data, columns=headers)
    df = df.replace("", pd.NA)

    for column in df.select_dtypes(include=["object", "string"]).columns:
        df[column] = df[column].astype("string")

    return df


def write_parquet(
    df: pd.DataFrame,
    output_dir: Path,
    dataset_name: str,
    spreadsheet_id: str,
    tab_name: str,
    ingested_at: str,
) -> Path:
    """Write one raw Google Sheets extract atomically as Parquet."""
    run_date = date.today().isoformat()
    table = pa.Table.from_pandas(df, preserve_index=False)
    metadata = {
        "_ingested_at": ingested_at,
        "_source_system": "google_sheets",
        "_source_spreadsheet": spreadsheet_id,
        "_source_tab": tab_name,
    }
    for name, value in metadata.items():
        table = table.append_column(name, pa.array([value] * len(df)))

    output_dir = output_dir / "google_sheets" / dataset_name / f"ingest_date={run_date}"
    output_dir.mkdir(parents=True, exist_ok=True)
    output_path = output_dir / "part-00000.parquet"
    temp_path = output_dir / "part-00000.parquet.tmp"

    try:
        pq.write_table(table, temp_path, compression="snappy")
        temp_path.replace(output_path)
    finally:
        temp_path.unlink(missing_ok=True)

    return output_path


def get_google_service_account_info() -> dict:
    """Retrieve the Google service-account JSON from Azure Key Vault."""
    if not AZURE_KEY_VAULT_URL:
        raise ValueError("AZURE_KEY_VAULT_URL is required")

    credential = DefaultAzureCredential()
    client = SecretClient(
        vault_url=AZURE_KEY_VAULT_URL,
        credential=credential,
    )
    secret = client.get_secret(AZURE_GOOGLE_SERVICE_ACCOUNT_SECRET_NAME)
    if not secret.value:
        raise ValueError(
            f"Azure Key Vault secret '{AZURE_GOOGLE_SERVICE_ACCOUNT_SECRET_NAME}' "
            "is empty"
        )
    return json.loads(secret.value)


def main() -> None:
    if not GOOGLE_SPREADSHEET_IDS:
        raise ValueError(
            "GOOGLE_SPREADSHEET_IDS must contain at least one spreadsheet ID"
        )
    if len(GOOGLE_SPREADSHEET_IDS) != len(SPREADSHEET_SOURCES):
        raise ValueError(
            "GOOGLE_SPREADSHEET_IDS must contain one ID for each configured sheet"
        )

    output_dir = Path(LOCAL_LANDING_DIR)
    output_dir.mkdir(parents=True, exist_ok=True)
    ingested_at = datetime.now(UTC).isoformat()

    creds = service_account.Credentials.from_service_account_info(
        get_google_service_account_info(),
        scopes=SCOPES,
    )
    service = build("sheets", "v4", credentials=creds, cache_discovery=False)

    for (name, tab_name), sheet_id in zip(
        SPREADSHEET_SOURCES.items(),
        GOOGLE_SPREADSHEET_IDS,
        strict=True,
    ):
        result = (
            service.spreadsheets()
            .values()
            .get(
                spreadsheetId=sheet_id,
                range=tab_name,
                valueRenderOption="UNFORMATTED_VALUE",
            )
            .execute()
        )
        df = rows_to_dataframe(result.get("values", []))
        if df.empty:
            print(f"[SKIP] {name}: sheet is empty.")
            continue

        output_path = write_parquet(
            df,
            output_dir,
            name,
            sheet_id,
            tab_name,
            ingested_at,
        )
        print(f"[OK] Saved {output_path} ({len(df)} rows)")


if __name__ == "__main__":
    main()
