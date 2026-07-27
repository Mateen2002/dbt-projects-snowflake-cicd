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
│   ├── macros/
│   │   └── log_dbt_run_version.sql               # Post-hook macro logging runs to DBT_VERSIONS table
│   ├── models/
│   │   ├── staging/
│   │   │   └── stg_customers.sql                 # Staging layer view model
│   │   ├── marts/
│   │   │   └── dim_customers.sql                 # Marts layer dimensional table model
│   │   └── schema.yml                            # Model documentation & quality tests
│   ├── seeds/
│   │   └── sample_customers.csv                  # Seed CSV file
│   ├── snapshots/
│   │   └── orders_snapshot.sql                   # Type-2 SCD Snapshot definition
│   ├── tests/
│   │   └── assert_positive_customer_ids.sql      # Singular dbt test
│   ├── dbt_project.yml                           # Core dbt project configuration
│   ├── packages.yml                              # dbt package dependencies
│   └── profiles.yml                              # Snowflake Key-Pair (RSA) dbt connection profiles
├── scripts/
│   ├── snowflake_setup/
│   │   └── setup_snowflake_service_account.sql   # Service account & RSA DDL for Snowflake
│   ├── migrations/
│   │   ├── init_account_migration_registry.sql   # DDL for DBT_VERSIONS registry table
│   │   ├── track_migration_status.sql            # Registry insert DML template
│   │   └── V001__create_base_schema.sql          # Sample versioned SQL migration
│   └── ci/
│       ├── setup_dbt_key.sh                      # RSA Key file setup script for dbt
│       ├── setup_snowflake_config.sh             # Snowflake CLI config generator
│       ├── run_migrations.sh                     # Runner script for versioned migration files
│       └── migration_registry.py                 # Python registry helper & version resolver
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

## 🚀 CI/CD Pipeline Workflow Stages

1. **`dbt-build-validate`**:
   - Parses and dry-compiles the project (`cd dbt && dbt parse && dbt compile`).

2. **`dbt-slim-ci`** (Triggers on Pull Requests):
   - Configures RSA key authentication via `scripts/ci/setup_dbt_key.sh`.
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
   - Automatically logs model version history to `Version_REGISTRY.SNOWFLAKE_HISTORY.DBT_VERSIONS`.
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

# 4. Run seeds & models
dbt seed
dbt run
dbt test
```
