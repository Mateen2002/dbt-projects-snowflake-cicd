#!/usr/bin/env python3
import hashlib
import os
import subprocess
import sys
from pathlib import Path


REGISTRY_DB = os.environ.get("VERSION_REGISTRY_DB", "Version_REGISTRY")
REGISTRY_SCHEMA = os.environ.get("VERSION_REGISTRY_SCHEMA", "SNOWFLAKE_HISTORY")
REGISTRY_TABLE = os.environ.get("VERSION_REGISTRY_TABLE", "DBT_VERSIONS")
REGISTRY_FQN = f"{REGISTRY_DB}.{REGISTRY_SCHEMA}.{REGISTRY_TABLE}"


def file_hash(path: str) -> str:
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def bump_patch(version: str) -> str:
    parts = version.split(".")
    while len(parts) < 3:
        parts.append("0")
    parts[2] = str(int(parts[2]) + 1)
    return ".".join(parts[:3])


def snow_query(sql: str) -> tuple[str, int]:
    result = subprocess.run(
        ["snow", "sql", "--query", sql],
        capture_output=True,
        text=True,
        check=False,
    )
    return result.stdout + result.stderr, result.returncode


HEADER_CELLS = {
    "MIGRATION_HASH",
    "VERSION",
    "STATE",
    "STORED_HASH",
    "STORED_VERSION",
    "SCRIPT_NAME",
}


def parse_table_row(output: str, expected_columns: int) -> list[str]:
    rows = parse_table_rows(output, expected_columns)
    return rows[-1] if rows else []


def parse_table_rows(output: str, expected_columns: int) -> list[list[str]]:
    rows: list[list[str]] = []
    for line in output.splitlines():
        stripped = line.strip()
        if not stripped.startswith("|") or not stripped.endswith("|"):
            continue
        cells = [cell.strip() for cell in stripped.strip("|").split("|")]
        if len(cells) != expected_columns:
            continue
        if any(cell.upper() in HEADER_CELLS for cell in cells):
            continue
        rows.append(cells)
    return rows


def lookup_latest_migration(script_name: str) -> tuple[str, str]:
    sql = f"""
SELECT MIGRATION_HASH, VERSION
FROM {REGISTRY_FQN}
WHERE SCRIPT_NAME = '{script_name}'
ORDER BY EXECUTION_TIME DESC
LIMIT 1;
""".strip()

    output, exit_code = snow_query(sql)
    if exit_code != 0:
        lowered = output.lower()
        if "does not exist" in lowered or "object does not exist" in lowered:
            return "", ""
        print(f"Warning: version lookup failed for {script_name}: {output}", file=sys.stderr)

    row = parse_table_row(output, 2)
    if not row:
        return "", ""
    return row[0], row[1]


def list_failed_migrations() -> list[str]:
    sql = f"""
SELECT SCRIPT_NAME
FROM (
  SELECT SCRIPT_NAME, MIGRATION_STATUS,
         ROW_NUMBER() OVER (PARTITION BY SCRIPT_NAME ORDER BY EXECUTION_TIME DESC) AS rn
  FROM {REGISTRY_FQN}
) latest
WHERE rn = 1 AND MIGRATION_STATUS = 'FAILED'
ORDER BY SCRIPT_NAME;
""".strip()

    output, exit_code = snow_query(sql)
    if exit_code != 0:
        lowered = output.lower()
        if "does not exist" in lowered or "object does not exist" in lowered:
            return []
        print(f"Warning: failed migration lookup failed: {output}", file=sys.stderr)
        return []

    return [row[0] for row in parse_table_rows(output, 1) if row[0]]


def resolve_version(base_version: str, script_name: str, sql_file: str) -> str:
    migration_hash = file_hash(sql_file)
    stored_hash, stored_version = lookup_latest_migration(script_name)

    if not stored_hash:
        print(f"Migration {script_name} not applied before; using {base_version}", file=sys.stderr)
        return base_version

    if stored_hash == migration_hash:
        resolved = stored_version or base_version
        print(
            f"Migration {script_name} unchanged; keeping version {resolved}",
            file=sys.stderr,
        )
        return resolved

    current_version = stored_version or base_version
    resolved = bump_patch(current_version)
    print(
        f"Migration {script_name} changed since last run; "
        f"bumping {current_version} -> {resolved}",
        file=sys.stderr,
    )
    return resolved


def render_init_sql(output_path: str) -> None:
    template_path = Path("scripts/migrations/init_account_migration_registry.sql")
    if not template_path.exists():
        template_path = Path("scripts/init_account_migration_registry.sql")
    template = template_path.read_text()
    replacements = {
        "{{REGISTRY_DATABASE}}": REGISTRY_DB,
        "{{REGISTRY_SCHEMA}}": REGISTRY_SCHEMA,
        "{{REGISTRY_TABLE}}": REGISTRY_TABLE,
    }
    for key, value in replacements.items():
        template = template.replace(key, value)
    Path(output_path).write_text(template)


def render_tracking_sql(
    version: str,
    status: str,
    script_name: str,
    migration_hash: str,
    target_db: str,
    target_schema: str,
    title: str,
    description: str,
    output_path: str,
) -> None:
    template_path = Path("scripts/migrations/track_migration_status.sql")
    if not template_path.exists():
        template_path = Path("scripts/track_migration_status.sql")
    template = template_path.read_text()
    replacements = {
        "{{REGISTRY_DATABASE}}": REGISTRY_DB,
        "{{REGISTRY_SCHEMA}}": REGISTRY_SCHEMA,
        "{{REGISTRY_TABLE}}": REGISTRY_TABLE,
        "{{VERSION}}": version,
        "{{STATUS}}": status,
        "{{SCRIPT_NAME}}": script_name,
        "{{MIGRATION_HASH}}": migration_hash,
        "{{TARGET_DATABASE}}": target_db,
        "{{TARGET_SCHEMA}}": target_schema,
        "{{TITLE}}": title,
        "{{DESCRIPTION}}": description,
    }
    for key, value in replacements.items():
        template = template.replace(key, value)
    Path(output_path).write_text(template)


def main() -> int:
    if len(sys.argv) < 2:
        print(
            "Usage: migration_registry.py <resolve|render-init|render-track|list-failed> ...",
            file=sys.stderr,
        )
        return 1

    command = sys.argv[1]
    if command == "list-failed":
        for script_name in list_failed_migrations():
            print(script_name)
        return 0

    if command == "resolve":
        base_version, script_name, sql_file = sys.argv[2:5]
        print(resolve_version(base_version, script_name, sql_file))
        return 0

    if command == "render-init":
        render_init_sql(sys.argv[2])
        return 0

    if command == "render-track":
        (
            output_path,
            version,
            status,
            script_name,
            sql_file,
            target_db,
            target_schema,
            title,
            description,
        ) = sys.argv[2:11]
        render_tracking_sql(
            version,
            status,
            script_name,
            file_hash(sql_file),
            target_db,
            target_schema,
            title,
            description,
            output_path,
        )
        return 0

    print(f"Unknown command: {command}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
