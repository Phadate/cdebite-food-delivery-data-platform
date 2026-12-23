# Deployment

## Infrastructure

Follow [Azure infrastructure](azure-infrastructure.md) for production Terraform deployment.

## Application image

Build the custom Airflow image:

```bash
docker compose --env-file .env \
  -f airflow/docker-compose.yaml build
```

## CI/CD

GitHub Actions validates Python checks and Terraform formatting/validation on pull requests.

Production infrastructure changes should be applied only after review and approval.
