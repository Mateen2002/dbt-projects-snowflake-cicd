#!/usr/bin/env python3
"""
Standalone Versioning Script for logging dbt executions in Snowflake.
Table FQN: Version_REGISTRY.SNOWFLAKE_HISTORY.DBT_VERSIONS
"""
import hashlib
import os
import subprocess
import sys

REGISTRY_DB = os.environ.get("VERSION_REGISTRY_DB", "Version_REGISTRY")
REGISTRY_SCHEMA = os.environ.get("VERSION_REGISTRY_SCHEMA", "SNOWFLAKE_HISTORY")
REGISTRY_TABLE = os.environ.get("VERSION_REGISTRY_TABLE", "DBT_VERSIONS")
REGISTRY_FQN = f"{REGISTRY_DB}.{REGISTRY_SCHEMA}.{REGISTRY_TABLE}"


def snow_query(sql: str) -> tuple[str, int]:
    try:
        result = subprocess.run(
            ["snow", "sql", "--query", sql],
            capture_output=True,
            text=True,
            check=False,
        )
    except FileNotFoundError:
        return "Snowflake CLI is not available in this environment.", 1
    except Exception as exc:
        return f"Snowflake CLI execution failed: {exc}", 1

    return result.stdout + result.stderr, result.returncode


def ensure_registry_table() -> bool:
    sql = f"""
CREATE DATABASE IF NOT EXISTS {REGISTRY_DB};
CREATE SCHEMA IF NOT EXISTS {REGISTRY_DB}.{REGISTRY_SCHEMA};
CREATE TABLE IF NOT EXISTS {REGISTRY_FQN} (
  SCRIPT_NAME STRING NOT NULL,
  VERSION STRING,
  TARGET_DATABASE STRING,
  TARGET_SCHEMA STRING,
  MIGRATION_STATUS STRING,
  MIGRATION_HASH STRING,
  EXECUTION_TIME TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
  INSTALLED_BY STRING DEFAULT CURRENT_USER(),
  INSTALLED_ON TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
  TITLE STRING,
  DESCRIPTION STRING
);
""".strip()
    out, exit_code = snow_query(sql)
    if exit_code != 0:
        print(
            "Skipping dbt version logging: Snowflake CLI authentication or access is unavailable.",
            file=sys.stderr,
        )
        return False
    return True


def log_version_entry(script_name: str, version: str, status: str, target_db: str, target_schema: str, description: str):
    sql = f"""
USE DATABASE {REGISTRY_DB};
USE SCHEMA {REGISTRY_DB}.{REGISTRY_SCHEMA};
INSERT INTO {REGISTRY_TABLE} (
  SCRIPT_NAME, VERSION, TARGET_DATABASE, TARGET_SCHEMA, MIGRATION_STATUS,
  MIGRATION_HASH, EXECUTION_TIME, INSTALLED_BY, INSTALLED_ON, TITLE, DESCRIPTION
) VALUES (
  '{script_name}', '{version}', '{target_db}', '{target_schema}', '{status}',
  'n/a', CURRENT_TIMESTAMP(), CURRENT_USER(), CURRENT_TIMESTAMP(), '{script_name}', '{description}'
);
""".strip()
    out, exit_code = snow_query(sql)
    if exit_code == 0:
        print(f"✓ Recorded dbt version entry in {REGISTRY_FQN} for {script_name} (v{version}) -> {status}")
    else:
        print("Skipping dbt version logging: Snowflake CLI authentication or access is unavailable.", file=sys.stderr)


def main():
    status = sys.argv[1] if len(sys.argv) > 1 else "SUCCESS"
    version = os.environ.get("DBT_VERSION_TAG", "1.0.0")
    target_db = os.environ.get("SNOWFLAKE_DATABASE", "DEMO_DB")
    target_schema = os.environ.get("SNOWFLAKE_SCHEMA", "DBT_PROD")

    if not ensure_registry_table():
        return
    log_version_entry("dbt_project_run", version, status, target_db, target_schema, "dbt pipeline execution run")


if __name__ == "__main__":
    main()
