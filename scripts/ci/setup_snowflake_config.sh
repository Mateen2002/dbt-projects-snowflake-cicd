#!/usr/bin/env bash
set -euo pipefail

CONFIG_DIR="${SNOWFLAKE_CONFIG_DIR:-${HOME}/.snowflake}"
KEY_DIR="${CONFIG_DIR}/keys"
KEY_PATH="${SNOWFLAKE_PRIVATE_KEY_PATH:-${KEY_DIR}/svc_account.p8}"
CONFIG_FILE="${CONFIG_DIR}/config.toml"

required_vars=(
  SNOWFLAKE_ACCOUNT
  SNOWFLAKE_USER
  SNOWFLAKE_PRIVATE_KEY
  SNOWFLAKE_WAREHOUSE
  SNOWFLAKE_ROLE
)

for var in "${required_vars[@]}"; do
  if [ -z "${!var:-}" ]; then
    echo "Missing required environment variable: ${var}" >&2
    exit 1
  fi
done

# Normalize Snowflake identifiers to uppercase as required by key-pair (JWT) authentication
SNOWFLAKE_ACCOUNT=$(echo "${SNOWFLAKE_ACCOUNT}" | tr '[:lower:]' '[:upper:]')
SNOWFLAKE_USER=$(echo "${SNOWFLAKE_USER}" | tr '[:lower:]' '[:upper:]')
SNOWFLAKE_ROLE=$(echo "${SNOWFLAKE_ROLE}" | tr '[:lower:]' '[:upper:]')
SNOWFLAKE_WAREHOUSE=$(echo "${SNOWFLAKE_WAREHOUSE}" | tr '[:lower:]' '[:upper:]')

mkdir -p "${KEY_DIR}"
chmod 700 "${KEY_DIR}"

if [[ "${SNOWFLAKE_PRIVATE_KEY}" == -----BEGIN* ]]; then
  printf '%s\n' "${SNOWFLAKE_PRIVATE_KEY}" > "${KEY_PATH}"
else
  echo "${SNOWFLAKE_PRIVATE_KEY}" | base64 -d > "${KEY_PATH}"
fi
chmod 600 "${KEY_PATH}"

{
  echo 'default_connection_name = "default"'
  echo ''
  echo '[connections.default]'
  echo "account = \"${SNOWFLAKE_ACCOUNT}\""
  echo "user = \"${SNOWFLAKE_USER}\""
  echo 'authenticator = "SNOWFLAKE_JWT"'
  echo "private_key_path = \"${KEY_PATH}\""
  echo "private_key_file = \"${KEY_PATH}\""
  echo "warehouse = \"${SNOWFLAKE_WAREHOUSE}\""
  echo "role = \"${SNOWFLAKE_ROLE}\""
  if [ -n "${SNOWFLAKE_PRIVATE_KEY_PASSPHRASE:-}" ]; then
    echo "private_key_passphrase = \"${SNOWFLAKE_PRIVATE_KEY_PASSPHRASE}\""
    echo "private_key_file_pwd = \"${SNOWFLAKE_PRIVATE_KEY_PASSPHRASE}\""
  fi
} > "${CONFIG_FILE}"

if [ -n "${SNOWFLAKE_PRIVATE_KEY_PASSPHRASE:-}" ] && [ -n "${GITHUB_ENV:-}" ]; then
  echo "PRIVATE_KEY_PASSPHRASE=${SNOWFLAKE_PRIVATE_KEY_PASSPHRASE}" >> "${GITHUB_ENV}"
fi

chmod 600 "${CONFIG_FILE}"
echo "Snowflake RSA config written to ${CONFIG_FILE}"
