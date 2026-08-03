# dbt Snowflake CI/CD Pipeline Repository

This repository contains a full **dbt (data build tool)** project integrated with **Snowflake** and automated through **GitHub Actions CI/CD**.

## 📁 Repository Directory Structure

```
dbt-snowflake/
├── .github/
│   ├── scripts/
│   │   └── verify-pr-approval.js                 # PR approval enforcement script
│   ├── workflows/
│   │   ├── auto-request-reviewers.yml            # Auto-requests code reviewers on PR open
│   │   ├── ci.yml                                # Main dbt Snowflake CI/CD pipeline
│   │   └── pr-review-required.yml                # Validates approvals & updates PR labels/comments
│   └── CODEOWNERS                                # Code ownership definition
├── dbt/                                          # Dedicated dbt project directory
│   ├── analyses/
│   │   └── example_analysis.sql                  # Compiled dbt SQL analysis queries
│   ├── macros/                                   # Custom dbt macros
│   ├── models/
│   │   ├── staging/
│   │   │   ├── stg_demo_table_0.sql              # Staging view model
│   │   │   └── stg_demo_table_1.sql              # Staging view model
│   │   ├── marts/
│   │   │   └── fct_demo_summary.sql              # Marts table model
│   │   ├── schema.yml                            # Model documentation & quality tests
│   │   └── sources.yml                           # Snowflake source definitions
│   ├── seeds/
│   │   └── sample_demo_data.csv                  # Seed CSV file
│   ├── snapshots/
│   │   └── orders_snapshot.sql                   # Type-2 SCD Snapshot definition
│   ├── tests/
│   │   └── assert_positive_ids.sql               # Singular dbt test
│   ├── dbt_project.yml                           # Core dbt project configuration
│   ├── packages.yml                              # dbt package dependencies
│   └── profiles.yml                              # Snowflake Key-Pair (RSA) dbt connection profiles
├── scripts/
│   └── setup_dbt_key.sh                          # RSA Key file setup script for dbt
├── .gitignore                                    # Git ignore patterns for dbt & secrets
└── README.md                                     # Repository documentation
```

---

## 🔐 Required GitHub Repository Secrets

Configure the following secrets under **Repository Settings ➔ Secrets and variables ➔ Actions**:

| Secret Name | Description | Example |
|---|---|---|
| `SNOWFLAKE_ACCOUNT` | Snowflake account identifier | `xy12345.us-east-1` |
| `SNOWFLAKE_USER` | Service account username | `SVC_GITHUB_CI` |
| `SNOWFLAKE_PRIVATE_KEY` | RSA Private Key (PEM format string) | `-----BEGIN PRIVATE KEY-----...` |
| `SNOWFLAKE_PRIVATE_KEY_PASSPHRASE` | (Optional) Passphrase for private key | `mySecretPassphrase` |
| `SNOWFLAKE_ROLE` | Snowflake role to assume | `GITHUB_CI_ROLE` or `SYSADMIN` |
| `SNOWFLAKE_WAREHOUSE` | Snowflake virtual warehouse | `COMPUTE_WH` |
| `SNOWFLAKE_DATABASE` | Target Snowflake database | `DEMO_DB` / `ANALYTICS` |
| `SNOWFLAKE_SCHEMA` | Target Snowflake schema | `DBT_DEV` / `DBT_PROD` |

---

## 🧱 Bootstrap Snowflake Role and Service User

Use the helper scripts in the scripts folder to create the Snowflake role, warehouse, database/schema, and service account used by this project.

```bash
# Option 1: run the shell helper (requires SnowSQL and your admin credentials)
SNOWFLAKE_ACCOUNT="your-account" \
SNOWFLAKE_USER="your-admin-user" \
SNOWFLAKE_PASSWORD="your-admin-password" \
SERVICE_PUBLIC_KEY="MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA..." \
bash scripts/create_snowflake_role_and_user.sh

# Option 2: review and run the SQL template manually in Snowflake
snowsql -a your-account -u your-admin-user -r ACCOUNTADMIN -f scripts/create_snowflake_role_and_user.sql
```

The defaults create a service user named `SVC_GITHUB_CI` and a role named `GITHUB_CI_ROLE` for the dbt CI workflow.

---

## 🚀 CI/CD Pipeline Workflow Stages

1. **`dbt-build-validate`**:
   - Parses and dry-compiles the dbt project (`cd dbt && dbt parse && dbt compile`).

2. **`dbt-slim-ci`** (Triggers on Pull Requests):
   - Configures RSA key authentication via `scripts/setup_dbt_key.sh`.
   - Downloads main branch `manifest.json` state artifact.
   - Executes Slim CI to build & test only modified models and downstream dependencies:
     ```bash
     cd dbt
     dbt run --target dev --select state:modified+ --state ./state
     dbt test --target dev --select state:modified+ --state ./state
     ```

3. **`dbt-deploy`** (Triggers on Pushes to `main` / `dev`):
   - Builds seeds, models, and runs data quality tests on production:
     ```bash
     cd dbt
     dbt seed --target prod
     dbt run --target prod
     dbt test --target prod
     ```
   - Uploads `dbt/target/manifest.json` as a build artifact for future PR state deferral.

---

## 🛠️ Local Development Quickstart

```bash
# Navigate to dbt subfolder
cd dbt

# 1. Install dependencies
pip install dbt-core dbt-snowflake

# 2. Install dbt packages
dbt deps

# 3. Test Snowflake connection
dbt debug

# 4. Run seeds, models & tests
dbt seed
dbt run
dbt test
```
