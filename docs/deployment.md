# Deployment

## Infrastructure

Follow [Azure infrastructure](azure-infrastructure.md) for production Terraform deployment.

## Application image

Build the custom Airflow image:

```bash
docker compose --env-file .env \
  -f airflow/docker-compose.yaml build
```

For the Azure VM, use the published image instead of building on the VM. The
production overlay keeps the local development Compose file intact:

1. In the successful Docker Hub workflow run, copy the immutable image tag that
   contains the Git SHA. Set `AIRFLOW_IMAGE` in the VM's root `.env` to
   `your-dockerhub-username/cdebite-airflow:<git-sha>`; do not deploy `latest`.
2. Keep the root `.env` limited to Compose interpolation settings:
   `AIRFLOW_IMAGE`, `AZURE_KEY_VAULT_URL`, `AZURE_KEY_VAULT_NAME`, and
   `AIRFLOW_DB_PASSWORD_FILE=/run/cdebite-airflow/postgres_password`. Copy
   `.env.production.example` to `.env.production` and fill in nonsecret source,
   storage, spreadsheet, and Databricks endpoint settings. The production overlay
   replaces the local `.env` container injection, so credentials in the local
   development `.env` are not passed to production containers. Put Airflow's
   Fernet key, SQLAlchemy URI, JWT secret, API secret key, initial admin
   password, Databricks service principal values, and AWS credentials in the
   Key Vault names listed in
   [the Airflow production setup](../dbt/README.md#airflow-production-secrets-and-executor).
   The SQLAlchemy URI password must match `airflow-postgres-password`.
3. If the Docker Hub repository is private, authenticate on the VM with a
   read-only Docker Hub access token. Supply it to `docker login` through
   standard input; do not put the token in this file or in shell history.
4. From the repository root on the VM, pull and start the pinned image through
   the managed-identity bootstrap script. It refreshes the root-only Postgres
   password file under `/run` each time, then runs Docker Compose:

   ```bash
   ./airflow/scripts/start-production.sh pull
   ./airflow/scripts/start-production.sh up -d --no-build
   ```

   Use the same script for subsequent `restart`, `stop`, or `down` operations,
   so the Postgres secret file is present whenever the Postgres container starts.

The production overlay binds the Airflow UI to `127.0.0.1:8080`. Connect to it
through an SSH tunnel instead of exposing port 8080 to the internet. The Azure
compute VM must be started before deployment. Restrict its SSH network rule to
your own public IP before starting it; the VM's compute subnet currently has no
network security group attached. The VM is presently deallocated.

## CI/CD

GitHub Actions validates Python checks and Terraform formatting/validation on pull requests.

Production infrastructure changes should be applied only after review and approval.
