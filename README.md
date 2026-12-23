# cdebite-food-delivery-data-platform

End-to-end data platform for CDEBite that ingests PostgreSQL, AWS S3, and Google Sheets data into Azure ADLS Gen2 and Databricks.

The platform uses dbt for dimensional modeling, Apache Airflow for orchestration, Terraform for infrastructure, and GitHub Actions for CI/CD.

## Documentation

- [Architecture](docs/architecture.md)
- [Azure infrastructure](docs/azure-infrastructure.md)
- [Local setup](docs/local-development.md)
- [Deployment](docs/deployment.md)
