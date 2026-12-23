import os

from dotenv import load_dotenv

load_dotenv()


def get_required_env(name: str) -> str:
    """Return a required environment variable or fail with a clear error."""
    value = os.getenv(name)
    if not value:
        raise ValueError(f"Missing required environment variable: {name}")
    return value


def parse_csv_env(name: str) -> list[str]:
    """Parse a comma-separated environment variable into non-empty values."""
    return [value.strip() for value in os.getenv(name, "").split(",") if value.strip()]


AWS_REGION = os.getenv("AWS_REGION", "eu-central-1")
AWS_SSM_PG_CREDENTIALS_PARAM = os.getenv(
    "AWS_SSM_PG_CREDENTIALS_PARAM",
    "/production/supabase/database/credentials",
)
POSTGRES_SCHEMA = os.getenv("PG_SCHEMA", "cde_capstone_project")

S3_BUCKET = os.getenv("AWS_S3_BUCKET")
S3_BASE_PREFIX = os.getenv("AWS_S3_BASE_PREFIX", "cdebite/")
S3_EVENTS_PREFIX = os.getenv("AWS_S3_EVENTS_PREFIX", "app_events/")
S3_GPS_PREFIX = os.getenv("AWS_S3_GPS_PREFIX", "driver_gps_pings/")

AZURE_KEY_VAULT_URL = os.getenv("AZURE_KEY_VAULT_URL")
AZURE_GOOGLE_SERVICE_ACCOUNT_SECRET_NAME = os.getenv(
    "AZURE_GOOGLE_SERVICE_ACCOUNT_SECRET_NAME",
    "google-service-account-json",
)
GOOGLE_SPREADSHEET_IDS = parse_csv_env("GOOGLE_SPREADSHEET_IDS")
LOCAL_LANDING_DIR = os.getenv("LOCAL_LANDING_DIR", "/tmp/cdebite_landing")
AZURE_STORAGE_CONTAINER_LANDING = os.getenv("AZURE_STORAGE_CONTAINER_LANDING")
SCOPES = ["https://www.googleapis.com/auth/spreadsheets.readonly"]
