FROM apache/airflow:3.4.1

USER root

COPY pyproject.toml uv.lock README.md ./
COPY src ./src
COPY --chown=airflow:root dbt ./dbt
COPY --chown=airflow:root airflow/dags ./dags
COPY --chown=airflow:root airflow/config ./config

USER airflow

RUN pip install --no-cache-dir .
RUN AIRFLOW_VERSION="$(airflow version)" \
    && PYTHON_VERSION="$(python -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')" \
    && pip install --no-cache-dir \
        --constraint "https://raw.githubusercontent.com/apache/airflow/constraints-${AIRFLOW_VERSION}/constraints-${PYTHON_VERSION}.txt" \
        apache-airflow-providers-microsoft-azure \
        apache-airflow-providers-smtp \
        'apache-airflow[celery]'
RUN python -m venv /home/airflow/dbt-venv \
    && /home/airflow/dbt-venv/bin/pip install --no-cache-dir "dbt-databricks==1.13.2"

ENV PATH="/home/airflow/dbt-venv/bin:${PATH}"

# Install the dbt packages
RUN dbt deps --project-dir ./dbt --profiles-dir ./dbt --target prod
