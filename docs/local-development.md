# Local development

Use the local dbt target to iterate against Azure Databricks. Use local Docker Compose when you need to check an Airflow DAG or change the image.

## Environment

From the repository root, copy the root template and fill the values for your own workspace and landing account.

```bash
cp .env.EXAMPLE .env
uv sync --python 3.13 --locked --all-groups
```

Set these keys in the local file.

| Setting | Value to supply |
| --- | --- |
| `DATABRICKS_HOST` | Your Azure Databricks workspace hostname. |
| `DATABRICKS_HTTP_PATH` | The full HTTP path from the SQL warehouse's connection details, including its actual warehouse ID. |
| `AZURE_STORAGE_ACCOUNT_NAME` | The storage account covered by your Landing external location. |
| `AZURE_STORAGE_CONTAINER_LANDING` | `landing` for the default Terraform layout. |

The `dev` target uses interactive OAuth and writes to `cdebite_dev`. Your user needs warehouse access, `READ FILES` on Landing and write privileges on the dev schemas. Use Python 3.13 when running the pinned Elementary CLI. The locked project also supports the repository's Python 3.14 setup for the general PR checks.

## dbt workflow

```bash
uv run --python 3.13 --env-file .env dbt deps --project-dir dbt --profiles-dir dbt --target dev
uv run --python 3.13 --env-file .env dbt debug --project-dir dbt --profiles-dir dbt --target dev
uv run --python 3.13 --env-file .env dbt build --project-dir dbt --profiles-dir dbt --target dev --select +fct_orders
```

Use a full `dbt build` after the focused selection when you want all models and tests. A full build includes the Elementary models. You can initialize just those models with `dbt run --select package:elementary` using the same project, profile and target flags. Generate a local report after you have test results.

```bash
uv run --python 3.13 --env-file .env edr report --project-dir dbt --profiles-dir dbt \
  --profile-target dev --project-profile-target dev --disable-samples true
```

If dbt reports that `dbt` does not exist, return to the repository root. If it rejects the path containing `<warehouse-id>`, replace that example with the actual HTTP path. A staging error about selecting files requires checking the compiled ADLS URL and the effective `READ FILES` grant for your user.

## Python checks and local Airflow

```bash
uv run --python 3.13 ruff check src tests
uv run --python 3.13 mypy src tests
uv run --python 3.13 pytest -q
```

The local Compose stack uses LocalExecutor. Set the local admin password and `FERNET_KEY` in `.env` before building. If you only need to check DAG loading, leave the DAG paused. Running the full ingestion DAG from the local stack also needs its `aws_credentials` Variable, an Azure identity available to the containers and a development set of cloud inputs. Run interactive dbt from your shell instead of expecting a background worker to complete a browser sign-in.

```bash
docker compose --env-file .env -f airflow/docker-compose.yaml up -d --build
docker compose --env-file .env -f airflow/docker-compose.yaml ps
docker compose --env-file .env -f airflow/docker-compose.yaml exec airflow-scheduler airflow dags list-import-errors
```

Keep `.env`, raw extracts, cloud credentials and generated reports out of source control. See [deployment](deployment.md) for the production stack.
