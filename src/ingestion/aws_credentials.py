"""AWS credential loading helpers for external source integrations."""

import os
from collections.abc import Mapping, MutableMapping
from typing import Any


def configure_aws_credentials(
    credentials: Mapping[str, Any],
    environ: MutableMapping[str, str] | None = None,
) -> None:
    """Load credential fields from a Key Vault JSON payload into the AWS env chain.

    Key Vault payloads may use the common lowercase boto3 field names or the
    uppercase environment variable names. Field matching is case-insensitive.
    """
    target = os.environ if environ is None else environ
    normalized = {str(key).strip().lower(): value for key, value in credentials.items()}
    required = {
        "aws_access_key_id": "AWS_ACCESS_KEY_ID",
        "aws_secret_access_key": "AWS_SECRET_ACCESS_KEY",
    }
    missing = [
        env_name
        for source_name, env_name in required.items()
        if not isinstance(normalized.get(source_name), str)
        or not normalized[source_name].strip()
    ]
    if missing:
        raise ValueError(
            "The aws_credentials Key Vault value must include nonempty fields: "
            f"{sorted(missing)}"
        )

    for source_name, env_name in required.items():
        target[env_name] = normalized[source_name]

    session_token = normalized.get("aws_session_token")
    if isinstance(session_token, str) and session_token.strip():
        target["AWS_SESSION_TOKEN"] = session_token
    else:
        target.pop("AWS_SESSION_TOKEN", None)
