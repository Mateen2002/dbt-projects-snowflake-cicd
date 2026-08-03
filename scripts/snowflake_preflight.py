#!/usr/bin/env python3
"""Verify Snowflake connectivity before dbt seed/run steps in CI."""

import os
import sys

import snowflake.connector
from cryptography.hazmat.primitives import serialization


def load_private_key():
    key_path = os.environ.get(
        "SNOWFLAKE_PRIVATE_KEY_PATH",
        "/tmp/snowflake_rsa_key.p8",
    )

    passphrase = os.environ.get(
        "SNOWFLAKE_PRIVATE_KEY_PASSPHRASE"
    )

    with open(key_path, "rb") as key_file:
        private_key = serialization.load_pem_private_key(
            key_file.read(),
            password=(
                passphrase.encode()
                if passphrase
                else None
            ),
        )

    return private_key.private_bytes(
        encoding=serialization.Encoding.DER,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    )


def main() -> int:
    private_key = load_private_key()

    conn = snowflake.connector.connect(
        account=os.environ["SNOWFLAKE_ACCOUNT"],
        user=os.environ["SNOWFLAKE_USER"],
        private_key=private_key,
        role=os.environ.get("SNOWFLAKE_ROLE", "GITHUB_CI_ROLE"),
        warehouse=os.environ.get("SNOWFLAKE_WAREHOUSE", "COMPUTE_WH"),
        database=os.environ.get("SNOWFLAKE_DATABASE", "DEMO_DB"),
        schema=os.environ.get("SNOWFLAKE_SCHEMA", "DBT_DEV"),
    )

    try:
        cur = conn.cursor()
        cur.execute(
            """
            SELECT 
                CURRENT_USER(),
                CURRENT_ROLE(),
                CURRENT_DATABASE(),
                CURRENT_SCHEMA()
            """
        )

        result = cur.fetchone()
        print(f"Snowflake connection successful: {result}")

    finally:
        conn.close()

    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"Snowflake preflight failed: {exc}", file=sys.stderr)
        raise SystemExit(1) from exc