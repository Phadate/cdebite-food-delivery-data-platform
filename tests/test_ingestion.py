import json
from pathlib import Path

import pandas as pd
import pyarrow.parquet as pq

from ingestion import config, gsheets_extractor, postgres_extractor


def test_parse_csv_env(monkeypatch) -> None:
    monkeypatch.setenv("TEST_CSV_VALUES", " one, two ,,three ")

    assert config.parse_csv_env("TEST_CSV_VALUES") == ["one", "two", "three"]


def test_rows_to_arrow_table_serializes_json_values() -> None:
    table = postgres_extractor.rows_to_arrow_table(
        [(1, {"status": "ok"}, ["a", "b"])],
        ["id", "properties", "tags"],
        "orders",
        "2026-12-20T08:00:00+00:00",
    )

    assert table.column("properties").to_pylist() == ['{"status": "ok"}']
    assert table.column("tags").to_pylist() == ['["a", "b"]']
    assert table.column("_source_table").to_pylist() == ["orders"]


def test_rows_to_dataframe_normalizes_empty_values() -> None:
    df = gsheets_extractor.rows_to_dataframe(
        [["name", "score"], ["Alice", ""], ["Bob", "7"]]
    )

    assert df["name"].dtype == pd.StringDtype()
    assert pd.isna(df.loc[0, "score"])
    assert df.loc[1, "score"] == "7"


def test_write_parquet_adds_source_metadata(tmp_path: Path) -> None:
    df = pd.DataFrame({"name": pd.Series(["Alice"], dtype="string")})

    output_path = gsheets_extractor.write_parquet(
        df,
        tmp_path,
        "marketing_campaigns_promos",
        "sheet-id",
        "Sheet1",
        "2026-12-20T08:00:00+00:00",
    )

    table = pq.read_table(output_path)
    assert table.column("_source_spreadsheet").to_pylist() == ["sheet-id"]
    assert table.column("_source_tab").to_pylist() == ["Sheet1"]
    assert table.column("_source_system").to_pylist() == ["google_sheets"]


def test_get_postgres_credentials_normalizes_and_validates(monkeypatch) -> None:
    credentials = {
        "host": "db.example.com",
        "port": 5432,
        "database_name": "cdebite",
        "username": "app",
        "password": "secret",
    }

    class SsmClient:
        def get_parameter(self, **_: object) -> dict:
            return {"Parameter": {"Value": json.dumps(credentials)}}

    class Session:
        def __init__(self, **_: object) -> None:
            pass

        def client(self, _: str) -> SsmClient:
            return SsmClient()

    monkeypatch.setattr(postgres_extractor.boto3, "Session", Session)

    normalized = postgres_extractor.get_postgres_credentials()

    assert normalized["dbname"] == "cdebite"
    assert normalized["user"] == "app"
    assert normalized["port"] == 5432
    assert normalized["sslmode"] == "require"


def test_get_google_service_account_info_from_key_vault(monkeypatch) -> None:
    account_info = {"client_email": "service@example.com", "private_key": "secret"}

    class SecretClient:
        def __init__(self, **_: object) -> None:
            pass

        def get_secret(self, name: str) -> object:
            assert name == "google-service-account-json"
            return type("Secret", (), {"value": json.dumps(account_info)})()

    class Credential:
        pass

    monkeypatch.setattr(gsheets_extractor, "SecretClient", SecretClient)
    monkeypatch.setattr(gsheets_extractor, "DefaultAzureCredential", Credential)
    monkeypatch.setattr(
        gsheets_extractor,
        "AZURE_KEY_VAULT_URL",
        "https://example.vault.azure.net/",
    )

    assert gsheets_extractor.get_google_service_account_info() == account_info
