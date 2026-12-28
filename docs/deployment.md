# Production deployment

GitHub Actions publishes the Linux AMD64 Airflow image to Docker Hub with a full Git commit SHA tag. The separate CD workflow resolves that tag to a digest and applies the digest to the VM. Airflow runs the production dbt models after data lands. CI runs the integration build against `cdebite_test`.

## Prepare the VM and release

- Provision Azure and Databricks using the two [Terraform roots](azure-infrastructure.md). Install Docker Engine and Compose v2 on the VM.
- Put the release's local and production Compose files and [startup wrapper](../airflow/scripts/start-production.sh) in the VM checkout. The workflow uses a fixed checkout directory and the wrapper contains a configured registry login username. Update them for your own VM and Docker Hub account. CD changes the image reference and restarts services. It does not copy updated host files.
- Keep the VM root `.env` protected. Set `AZURE_KEY_VAULT_URL` and `AIRFLOW_IMAGE=<DOCKERHUB_USER>/cdebite-airflow@sha256:<IMAGE_DIGEST>`. Fill in the nonsecret runtime settings in `.env.production` from [the production example](../.env.production.example).
- Populate [the Key Vault secrets](../README.md#3-populate-azure-key-vault), including the Docker Hub pull token and the matching PostgreSQL secret and SQLAlchemy URI. Airflow uses a runtime secret file in `/run` for the database container. The startup wrapper recreates it after VM boot.
- Configure the GitHub `production` environment with reviewers, restrict it to `main` and set Azure OIDC and Docker Hub credentials as described in [the CI/CD setup](../README.md#6-configure-github-actions-and-deploy). CD uses the production VM scope. The test dbt principal is a different role from the Azure deployment identity.

## Deploy and verify

On `main`, open **Publish Airflow image** and copy the successful build's full commit SHA. Record the old digest for recovery. Dispatch **CD** with that SHA, select whether the VM needs to start and approve the GitHub environment deployment. Use a window without an active production DAG because Compose can recreate the worker.

The [CD workflow](../.github/workflows/cd.yml) runs Bash in Azure VM Run Command. It writes the digest to the Compose environment, pulls the image, runs Compose and checks the deployed digest and container health. A guest verification marker is required for the GitHub job to pass. The current health wait is 5-15 minutes. If it times out, inspect the running containers before retrying. The new digest can already be active while health checks are still failing.

For bootstrap or authorized manual recovery, use the wrapper from the VM checkout.

```bash
sudo ./airflow/scripts/start-production.sh config --quiet
sudo ./airflow/scripts/start-production.sh pull
sudo ./airflow/scripts/start-production.sh up -d --no-build --pull never
sudo ./airflow/scripts/start-production.sh ps
sudo ./airflow/scripts/start-production.sh exec airflow-scheduler airflow dags list-import-errors
```

A healthy run has a successful init container and healthy API server, scheduler, DAG processor, triggerer, Celery worker, PostgreSQL and Redis. The production API server is bound to VM loopback. Use an SSH tunnel to access it.

```bash
ssh -N -L 8081:127.0.0.1:8081 '<VM_USER>@<VM_HOST>'
```

In Airflow, verify the three source tasks and `run_dbt_build` in one production run. Review the dbt test summary, check the task logs in `airflow-logs`, and confirm the terminal email if notifications are enabled.

## Recovery

| Symptom | Check first |
| --- | --- |
| Green control-plane request with no deployed image | Check the guest verification marker and the running container image. An accepted Run Command request alone does not prove the script deployed anything. |
| PostgreSQL stops after reboot | Rerun the startup wrapper so the managed identity can fetch the runtime password file. Verify vault access and the secret mount before starting the stack. |
| Worker or DAG processor still unhealthy | Inspect container health results and VM load. The production overlay caps worker concurrency at two and DAG parsing at one process. Confirm the VM has that overlay before tuning further. |
| dbt SQL session fails or staging reads are denied | Verify the service principal's SQL entitlement and warehouse access, then check the exact compiled Landing path against the location with `READ FILES`. |

If a release must be rolled back, redeploy the recorded previous digest if retained in Docker Hub. Check host file compatibility before changing the pin and verify the stack again. The workflow does not automatically roll back. Retain the PostgreSQL volume during routine deployment and recovery.
