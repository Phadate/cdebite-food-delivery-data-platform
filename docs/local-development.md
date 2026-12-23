# Local development

## Prerequisites

- Python 3.14
- `uv`
- Docker Desktop
- Azure CLI

## Python setup

```bash
uv sync --all-groups
uv run pytest
uv run ruff check src tests
uv run mypy src tests
```

## Airflow setup

Copy the environment template and replace placeholders:

```bash
cp .env.EXAMPLE .env
docker compose --env-file .env \
  -f airflow/docker-compose.yaml up -d
```

Never commit `.env` or service-account JSON files.
