#!/usr/bin/env python3
"""Verify Snowflake connectivity before dbt seed/run steps in CI."""
import os
import sys

from snowflake.connector import connect


def main() -> int:
    conn = connect(
        account=os.environ.get("SNOWFLAKE_ACCOUNT"),
        user=os.environ.get("SNOWFLAKE_USER"),
        private_key_path=os.environ.get("SNOWFLAKE_PRIVATE_KEY_PATH", "/tmp/snowflake_rsa_key.p8"),
        password=os.environ.get("SNOWFLAKE_PRIVATE_KEY_PASSPHRASE", ""),
        role=os.environ.get("SNOWFLAKE_ROLE", "GITHUB_CI_ROLE"),
        warehouse=os.environ.get("SNOWFLAKE_WAREHOUSE", "COMPUTE_WH"),
        database=os.environ.get("SNOWFLAKE_DATABASE", "DEMO_DB"),
        schema=os.environ.get("SNOWFLAKE_SCHEMA", "DBT_DEV"),
    )
    try:
        cur = conn.cursor()
        cur.execute("SELECT CURRENT_DATABASE(), CURRENT_SCHEMA()")
        cur.fetchall()
    finally:
        conn.close()
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"Snowflake preflight failed: {exc}", file=sys.stderr)
        raise SystemExit(1) from exc
