FROM apache/airflow:3.4.1

USER root

COPY pyproject.toml uv.lock README.md ./
COPY src ./src

USER airflow

RUN pip install --no-cache-dir .