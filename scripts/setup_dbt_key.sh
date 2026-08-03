#!/usr/bin/env bash
set -euo pipefail

KEY_PATH="${1:-/tmp/snowflake_rsa_key.p8}"

if [ -z "${SNOWFLAKE_PRIVATE_KEY:-}" ]; then
  echo "Error: SNOWFLAKE_PRIVATE_KEY environment variable is not set." >&2
  exit 1
fi

mkdir -p "$(dirname "$KEY_PATH")"

RAW_VALUE="${SNOWFLAKE_PRIVATE_KEY}"

# Handle GitHub Actions secrets that may contain literal escaped newlines like \n
RAW_VALUE="${RAW_VALUE//\\n/$'\n'}"

# If the value already looks like PEM text, write it as-is.
if [[ "${RAW_VALUE}" == -----BEGIN* ]]; then
  printf '%s\n' "${RAW_VALUE}" > "${KEY_PATH}"
else
  # Otherwise try base64 decode first.
  if ! echo "${RAW_VALUE}" | base64 -d > "${KEY_PATH}" 2>/dev/null; then
    # Fall back to writing the raw value if it's already a file content blob.
    printf '%s\n' "${RAW_VALUE}" > "${KEY_PATH}"
  fi
fi

chmod 600 "${KEY_PATH}"
echo "✓ Snowflake RSA Key file created at ${KEY_PATH}"
