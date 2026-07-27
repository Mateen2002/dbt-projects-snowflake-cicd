#!/usr/bin/env bash
set -euo pipefail

REGISTRY_DATABASE="${VERSION_REGISTRY_DB:-Version_REGISTRY}"
REGISTRY_SCHEMA="${VERSION_REGISTRY_SCHEMA:-SNOWFLAKE_HISTORY}"
REGISTRY_TABLE="${VERSION_REGISTRY_TABLE:-DBT_VERSIONS}"
export VERSION_REGISTRY_DB="$REGISTRY_DATABASE"
export VERSION_REGISTRY_SCHEMA="$REGISTRY_SCHEMA"
export VERSION_REGISTRY_TABLE="$REGISTRY_TABLE"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

extract_target_from_sql() {
  local sql_file="$1"
  local db="" schema="" full_schema=""

  db=$(grep -Eio "USE[[:space:]]+DATABASE[[:space:]]+[A-Za-z0-9_\"']+" "$sql_file" | tail -1 | sed -E 's/.*DATABASE[[:space:]]+//; s/[";]//g')
  if [ -z "$db" ]; then
    db=$(grep -Eio "CREATE[[:space:]]+DATABASE([[:space:]]+IF[[:space:]]+NOT[[:space:]]+EXISTS)?[[:space:]]+[A-Za-z0-9_\"']+" "$sql_file" | tail -1 | sed -E 's/.*DATABASE([[:space:]]+IF[[:space:]]+NOT[[:space:]]+EXISTS)?[[:space:]]+//; s/[";]//g')
  fi

  schema=$(grep -Eio "USE[[:space:]]+SCHEMA[[:space:]]+[A-Za-z0-9_\"']+(\.[A-Za-z0-9_\"']+)?" "$sql_file" | tail -1 | sed -E 's/.*SCHEMA[[:space:]]+//; s/[";]//g')
  full_schema=$(grep -Eio "CREATE[[:space:]]+SCHEMA([[:space:]]+IF[[:space:]]+NOT[[:space:]]+EXISTS)?[[:space:]]+[A-Za-z0-9_\"']+\.[A-Za-z0-9_\"']+" "$sql_file" | tail -1 | sed -E 's/.*SCHEMA([[:space:]]+IF[[:space:]]+NOT[[:space:]]+EXISTS)?[[:space:]]+//; s/[";]//g')

  if [ -n "$schema" ] && [[ "$schema" == *.* ]]; then
    db="${schema%%.*}"
    schema="${schema#*.}"
  elif [ -z "$schema" ] && [ -n "$full_schema" ]; then
    schema="${full_schema#*.}"
  fi
  if [ -z "$db" ] && [ -n "$full_schema" ]; then
    db="${full_schema%%.*}"
  fi
  if [ -z "$schema" ] && [ -n "$full_schema" ]; then
    schema="${full_schema#*.}"
  fi

  echo "${db}|${schema}"
}

derive_migration_metadata() {
  local sql_file="$1"
  local version="1.0.0" script_name

  script_name="$(basename "$sql_file")"
  if [[ "$script_name" =~ V([0-9]{3}) ]]; then
    local migration_number="$((10#${BASH_REMATCH[1]}))"
    version="1.0.$((migration_number - 1))"
  fi

  printf '%s|%s\n' "$version" "$script_name"
}

ensure_account_migration_registry() {
  local temp_sql_file

  echo "Ensuring account-level migration registry at ${REGISTRY_DATABASE}.${REGISTRY_SCHEMA}.${REGISTRY_TABLE}"
  temp_sql_file="$(mktemp)"
  python "${SCRIPT_DIR}/migration_registry.py" render-init "$temp_sql_file"
  snow sql --filename "$temp_sql_file"
  snow sql --query "ALTER TABLE ${REGISTRY_DATABASE}.${REGISTRY_SCHEMA}.${REGISTRY_TABLE} DROP PRIMARY KEY;" >/dev/null 2>&1 || true
  rm -f "$temp_sql_file"
}

resolve_migration_version() {
  local base_version="$1"
  local script_name="$2"
  local sql_file="$3"

  python "${SCRIPT_DIR}/migration_registry.py" resolve "$base_version" "$script_name" "$sql_file"
}

prepare_sql_file() {
  local sql_file="$1"
  local version="$2"
  local temp_sql_file="$(mktemp)"
  local metadata script_name

  metadata=$(derive_migration_metadata "$sql_file")
  script_name="${metadata#*|}"
  if [ -z "$version" ]; then
    version="${metadata%%|*}"
  fi

  python - "$sql_file" "$temp_sql_file" "$version" "$script_name" <<'PY'
import sys
from pathlib import Path

source_path = Path(sys.argv[1])
target_path = Path(sys.argv[2])
version = sys.argv[3]
script_name = sys.argv[4]

content = source_path.read_text()
content = content.replace('{{VERSION}}', version)
content = content.replace('{{SCRIPT_NAME}}', script_name)
target_path.write_text(content)
PY

  echo "$temp_sql_file"
}

extract_migration_description() {
  local sql_file="$1"
  local description

  description=$(grep -Eio '^[[:space:]]*--[[:space:]]*description:[[:space:]]*.+' "$sql_file" | head -1 | sed -E 's/^[[:space:]]*--[[:space:]]*description:[[:space:]]*//I')
  if [ -z "$description" ]; then
    description="Applied migration script"
  fi

  echo "$description"
}

track_migration_result() {
  local sql_file="$1"
  local status="$2"
  local version="$3"
  local script_name target_info target_db target_schema description title tracking_sql

  script_name="$(basename "$sql_file")"
  target_info=$(extract_target_from_sql "$sql_file")
  target_db="${target_info%%|*}"
  target_schema="${target_info#*|}"
  description="$(extract_migration_description "$sql_file")"
  title="${script_name%.sql}"
  tracking_sql="$(mktemp)"

  echo "Recording ${status} in account registry for ${script_name} -> ${target_db}.${target_schema} (version ${version})"
  python "${SCRIPT_DIR}/migration_registry.py" render-track \
    "$tracking_sql" \
    "$version" \
    "$status" \
    "$script_name" \
    "$sql_file" \
    "$target_db" \
    "$target_schema" \
    "$title" \
    "$description"
  snow sql --filename "$tracking_sql"
  rm -f "$tracking_sql"
}

echo "🚀 Running changed database migration files..."

if [ -n "${CHANGED_FILES:-}" ]; then
  ensure_account_migration_registry

  while IFS= read -r sql_file; do
    [ -z "$sql_file" ] && continue
    echo "Running ${sql_file}"

    metadata=$(derive_migration_metadata "$sql_file")
    base_version="${metadata%%|*}"
    script_name="${metadata#*|}"
    resolved_version="$(resolve_migration_version "$base_version" "$script_name" "$sql_file")"

    prepared_sql_file=$(prepare_sql_file "$sql_file" "$resolved_version")

    set +e
    snow sql --filename "$prepared_sql_file"
    migration_exit_code=$?
    set -e

    rm -f "$prepared_sql_file"

    if [ "$migration_exit_code" -eq 0 ]; then
      track_migration_result "$sql_file" "SUCCESS" "$resolved_version"
    else
      track_migration_result "$sql_file" "FAILED" "$resolved_version"
    fi

    if [ "$migration_exit_code" -ne 0 ]; then
      exit "$migration_exit_code"
    fi
  done <<< "$CHANGED_FILES"
else
  echo "No changed migration files provided."
fi
