#!/usr/bin/env bash
set -euo pipefail

KEY_PATH="${1:-/tmp/snowflake_rsa_key.p8}"

if [ -z "${SNOWFLAKE_PRIVATE_KEY:-}" ]; then
  echo "Error: SNOWFLAKE_PRIVATE_KEY environment variable is not set." >&2
  exit 1
fi

mkdir -p "$(dirname "$KEY_PATH")"

if [[ "${SNOWFLAKE_PRIVATE_KEY}" == -----BEGIN* ]]; then
  printf '%s\n' "${SNOWFLAKE_PRIVATE_KEY}" > "${KEY_PATH}"
else
  echo "${SNOWFLAKE_PRIVATE_KEY}" | base64 -d > "${KEY_PATH}"
fi

chmod 600 "${KEY_PATH}"
echo "✓ Snowflake RSA Key file created at ${KEY_PATH}"
