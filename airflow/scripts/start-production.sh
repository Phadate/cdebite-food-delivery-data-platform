#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo_root"

if [[ ! -f .env ]]; then
  echo "Create the protected VM .env file first (Compose interpolation settings)." >&2
  exit 1
fi
if [[ ! -f .env.production ]]; then
  echo "Copy .env.production.example to the protected VM .env.production file first." >&2
  exit 1
fi
if [[ ${EUID} -ne 0 ]]; then
  echo "Run this script with sudo so Docker and /run/cdebite-airflow are available." >&2
  exit 1
fi

# Keep the small VM .env limited to nonsecret Compose interpolation settings.
# Do not source it into this process; Compose reads only the values it needs.
vault_url="$(sed -n 's/^AZURE_KEY_VAULT_URL=//p' .env | tail -n 1)"
: "${vault_url:?Set AZURE_KEY_VAULT_URL in the protected VM .env}"

airflow_image="$(sed -n 's/^AIRFLOW_IMAGE=//p' .env | tail -n 1 | tr -d '\"' | tr -d "'")"
if [[ ! "$airflow_image" =~ ^[^@[:space:]]+@sha256:[0-9a-f]{64}$ ]]; then
  echo "AIRFLOW_IMAGE must be pinned to a Docker digest (repository@sha256:<64 hex characters>)." >&2
  echo "Deploy through .github/workflows/deploy-production.yml to update the VM safely." >&2
  exit 1
fi

secret_dir=/run/cdebite-airflow
install -d -m 700 "$secret_dir"
umask 077
python3 - "$vault_url" "$secret_dir" <<'PY'
import json
import sys
from pathlib import Path
from urllib.parse import urlencode, urlparse
from urllib.request import Request, urlopen

vault_url = sys.argv[1].strip().strip("\"'").rstrip("/")
secret_dir = Path(sys.argv[2])
parsed = urlparse(vault_url)
if parsed.scheme != "https" or not parsed.hostname:
    raise SystemExit("AZURE_KEY_VAULT_URL must be an HTTPS Key Vault URL")

imds_query = urlencode(
    {"api-version": "2018-02-01", "resource": "https://vault.azure.net"}
)
imds_request = Request(
    f"http://169.254.169.254/metadata/identity/oauth2/token?{imds_query}",
    headers={"Metadata": "true"},
)
with urlopen(imds_request, timeout=10) as response:
    access_token = json.load(response)["access_token"]

for secret_name, filename in (
    ("airflow-postgres-password", "postgres_password"),
    ("airflow-config-fernet-key", "fernet_key"),
    ("dockerhub-pull-token", "dockerhub_pull_token"),
):
    secret_url = f"{vault_url}/secrets/{secret_name}?api-version=7.4"
    request = Request(secret_url, headers={"Authorization": f"Bearer {access_token}"})
    with urlopen(request, timeout=15) as response:
        value = json.load(response)["value"]
    if not value:
        raise SystemExit(f"Key Vault secret is empty: {secret_name}")
    path = secret_dir / filename
    path.write_text(value, encoding="utf-8")
    path.chmod(0o600)
PY

export AIRFLOW_DB_PASSWORD_FILE="$secret_dir/postgres_password"
# The base Compose file requires this interpolation variable even though the
# production overlay resets it and Airflow resolves the key through Key Vault.
export FERNET_KEY="$(cat "$secret_dir/fernet_key")"
docker_config_dir="$(mktemp -d "$secret_dir/docker-config.XXXXXX")"
export DOCKER_CONFIG="$docker_config_dir"
cleanup() {
  docker logout >/dev/null 2>&1 || true
  rm -rf -- "$docker_config_dir"
}
trap cleanup EXIT
docker login --username phadate --password-stdin \
  < "$secret_dir/dockerhub_pull_token"

docker compose --env-file .env \
  -f airflow/docker-compose.yaml \
  -f airflow/docker-compose.production.yaml \
  "$@"
