#!/usr/bin/env bash
# Run dbt with a short-lived token from the Databricks CLI login. Usage: scripts/dbt.sh build
set -euo pipefail
cd "$(dirname "$0")/../dbt"
DATABRICKS_HOST=$(databricks auth env | python3 -c "import json,sys; print(json.load(sys.stdin)['env']['DATABRICKS_HOST'])")
DATABRICKS_TOKEN=$(databricks auth token | python3 -c "import json,sys; print(json.load(sys.stdin)['access_token'])")
DATABRICKS_HTTP_PATH=/sql/1.0/warehouses/$(databricks warehouses list -o json | python3 -c "import json,sys; print(json.load(sys.stdin)[0]['id'])")
export DATABRICKS_HOST DATABRICKS_TOKEN DATABRICKS_HTTP_PATH DBT_PROFILES_DIR=.
exec ../.venv/bin/dbt "$@"
