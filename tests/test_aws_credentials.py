import pytest

from ingestion.aws_credentials import configure_aws_credentials


def test_configure_aws_credentials_accepts_lowercase_key_vault_fields() -> None:
    environ: dict[str, str] = {}

    configure_aws_credentials(
        {
            "aws_access_key_id": "test-access-key",
            "aws_secret_access_key": "test-secret-key",
            "region_name": "eu-central-1",
        },
        environ,
    )

    assert environ["AWS_ACCESS_KEY_ID"] == "test-access-key"
    assert environ["AWS_SECRET_ACCESS_KEY"] == "test-secret-key"
    assert "AWS_SESSION_TOKEN" not in environ


def test_configure_aws_credentials_accepts_uppercase_environment_names() -> None:
    environ: dict[str, str] = {}

    configure_aws_credentials(
        {
            "AWS_ACCESS_KEY_ID": "test-access-key",
            "AWS_SECRET_ACCESS_KEY": "test-secret-key",
            "AWS_SESSION_TOKEN": "test-session-token",
        },
        environ,
    )

    assert environ["AWS_ACCESS_KEY_ID"] == "test-access-key"
    assert environ["AWS_SECRET_ACCESS_KEY"] == "test-secret-key"
    assert environ["AWS_SESSION_TOKEN"] == "test-session-token"


def test_configure_aws_credentials_rejects_missing_or_empty_fields() -> None:
    environ: dict[str, str] = {}

    with pytest.raises(ValueError, match="AWS_ACCESS_KEY_ID"):
        configure_aws_credentials(
            {"aws_access_key_id": " ", "region_name": "eu-central-1"},
            environ,
        )

    assert environ == {}
