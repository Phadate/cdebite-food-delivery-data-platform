from pathlib import Path

import pyarrow.parquet as pq
import pytest

from ingestion import gsheets_extractor


class FakeValues:
    def __init__(self, responses: dict[str, dict[str, list]]) -> None:
        self.responses = responses
        self.spreadsheet_id = ""

    def get(self, *, spreadsheetId: str, **_: object) -> "FakeValues":
        self.spreadsheet_id = spreadsheetId
        return self

    def execute(self) -> dict[str, list]:
        return self.responses[self.spreadsheet_id]


class FakeSpreadsheets:
    def __init__(self, values: FakeValues) -> None:
        self.fake_values = values

    def values(self) -> FakeValues:
        return self.fake_values


class FakeService:
    def __init__(self, responses: dict[str, dict[str, list]]) -> None:
        self.fake_spreadsheets = FakeSpreadsheets(FakeValues(responses))

    def spreadsheets(self) -> FakeSpreadsheets:
        return self.fake_spreadsheets


def configure_main(
    monkeypatch,
    tmp_path: Path,
    responses: dict[str, dict[str, list]],
) -> None:
    monkeypatch.setattr(
        gsheets_extractor,
        "SPREADSHEET_SOURCES",
        {
            "courier_shifts_incentives": "Sheet1",
            "support_refunds_disputes": "Sheet1",
        },
    )
    monkeypatch.setattr(
        gsheets_extractor,
        "GOOGLE_SPREADSHEET_IDS",
        ["sheet-1", "sheet-2"],
    )
    monkeypatch.setattr(gsheets_extractor, "LOCAL_LANDING_DIR", str(tmp_path))
    monkeypatch.setattr(
        gsheets_extractor,
        "get_google_service_account_info",
        lambda: {"client_email": "service@example.com"},
    )
    monkeypatch.setattr(
        gsheets_extractor.service_account.Credentials,
        "from_service_account_info",
        staticmethod(lambda *_args, **_kwargs: object()),
    )
    monkeypatch.setattr(
        gsheets_extractor,
        "build",
        lambda *_args, **_kwargs: FakeService(responses),
    )


def test_main_extracts_non_empty_sheets_and_skips_empty_sheets(
    tmp_path: Path,
    monkeypatch,
) -> None:
    configure_main(
        monkeypatch,
        tmp_path,
        {
            "sheet-1": {"values": []},
            "sheet-2": {
                "values": [
                    ["name", "score"],
                    ["Alice", "9"],
                ]
            },
        },
    )

    gsheets_extractor.main()

    output_files = list(
        tmp_path.glob(
            "google_sheets/support_refunds_disputes/ingest_date=*/part-00000.parquet"
        )
    )
    assert len(output_files) == 1
    table = pq.read_table(output_files[0])
    assert table.column("name").to_pylist() == ["Alice"]
    assert table.column("_source_spreadsheet").to_pylist() == ["sheet-2"]
    assert not list(
        tmp_path.glob(
            "google_sheets/courier_shifts_incentives/ingest_date=*/part-00000.parquet"
        )
    )


def test_main_propagates_google_sheets_api_failure(
    tmp_path: Path,
    monkeypatch,
) -> None:
    class FailingValues:
        def get(self, **_: object) -> "FailingValues":
            return self

        def execute(self) -> dict[str, list]:
            raise RuntimeError("Sheets API unavailable")

    class FailingSpreadsheets:
        def values(self) -> FailingValues:
            return FailingValues()

    class FailingService:
        def spreadsheets(self) -> FailingSpreadsheets:
            return FailingSpreadsheets()

    configure_main(monkeypatch, tmp_path, {})
    monkeypatch.setattr(
        gsheets_extractor,
        "build",
        lambda *_args, **_kwargs: FailingService(),
    )

    with pytest.raises(RuntimeError, match="Sheets API unavailable"):
        gsheets_extractor.main()
