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
2. Set `AIRFLOW_DB_PASSWORD`, `AIRFLOW_JWT_SECRET`, `FERNET_KEY`, and the Airflow
   admin credentials in that `.env`. Use generated values and do not commit the
   file. `AIRFLOW_DB_PASSWORD` should be URL-safe; a random hex value works.
3. If the Docker Hub repository is private, authenticate on the VM with a
   read-only Docker Hub access token. Supply it to `docker login` through
   standard input; do not put the token in this file or in shell history.
4. From the repository root on the VM, pull and start the pinned image:

   ```bash
   docker compose --env-file .env \
     -f airflow/docker-compose.yaml \
     -f airflow/docker-compose.production.yaml pull

   docker compose --env-file .env \
     -f airflow/docker-compose.yaml \
     -f airflow/docker-compose.production.yaml up -d --no-build
   ```

The production overlay binds the Airflow UI to `127.0.0.1:8080`. Connect to it
through an SSH tunnel instead of exposing port 8080 to the internet. The Azure
compute VM must be started before deployment. Restrict its SSH network rule to
your own public IP before starting it; the VM's compute subnet currently has no
network security group attached. The VM is presently deallocated.

## CI/CD

GitHub Actions validates Python checks and Terraform formatting/validation on pull requests.

Production infrastructure changes should be applied only after review and approval.
