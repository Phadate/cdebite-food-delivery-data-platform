FROM apache/airflow:3.4.1

USER root

COPY pyproject.toml uv.lock README.md ./
COPY src ./src
COPY --chown=airflow:root dbt ./dbt

USER airflow

RUN pip install --no-cache-dir .
RUN python -m venv /home/airflow/dbt-venv \
    && /home/airflow/dbt-venv/bin/pip install --no-cache-dir "dbt-databricks==1.13.2"

ENV PATH="/home/airflow/dbt-venv/bin:${PATH}"
