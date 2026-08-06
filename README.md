# dbt Snowflake CI/CD Pipeline Repository

This repository contains a **dbt project** deployed and executed using **[dbt Projects on Snowflake](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake)** — dbt's `build`/`compile`/`run`/`test` commands execute natively *inside* Snowflake, not on a separate compute host. Deployment and orchestration are automated through GitHub Actions using the **Snowflake CLI (`snow`)**.

## 📁 Repository Directory Structure

```
dbt-snowflake/
├── .github/
│   ├── scripts/
│   │   └── verify-pr-approval.js                 # PR approval enforcement script
│   ├── workflows/
│   │   ├── auto-request-reviewers.yml            # Auto-requests code reviewers on PR open
│   │   ├── ci.yml                                # Main dbt Projects on Snowflake CI/CD pipeline
│   │   └── pr-review-required.yml                # Validates approvals & updates PR labels/comments
│   └── CODEOWNERS                                # Code ownership definition
├── dbt/                                          # Dedicated dbt project directory
│   ├── analyses/
│   │   └── example_analysis.sql
│   ├── macros/
│   ├── models/
│   │   ├── staging/
│   │   │   ├── stg_demo_table_0.sql              # Staging model (record_id, record_name, created_timestamp, source_table)
│   │   │   ├── stg_demo_table_1.sql              # Staging model
│   │   │   └── stg_demo_table_2.sql              # Staging model
│   │   ├── marts/
│   │   │   ├── fct_demo_summary.sql              # Fact model consolidating demo tables
│   │   │   └── dim_demo_records.sql              # Deduplicated dimension-style mart
│   │   ├── schema.yml                            # Model documentation & quality tests
│   │   └── sources.yml                           # Snowflake source definitions
│   ├── seeds/
│   │   └── sample_demo_data.csv
│   ├── snapshots/
│   │   └── orders_snapshot.sql
│   ├── tests/
│   │   └── assert_positive_ids.sql
│   ├── dbt_project.yml                           # Core dbt project configuration (profile: 'dbt_snowflake_profile')
│   ├── packages.yml                              # dbt package dependencies (dbt-labs/dbt_utils)
│   └── profiles.yml                              # ⚠️ Rendered fresh at CI time — do not hand-edit, see below
├── setup_dbt_external_access.sql                 # One-time Snowflake setup: network rule + external access integration
└── README.md
```

> ⚠️ **`dbt/profiles.yml` is generated on every CI run** by a "Render profiles.yml" step in `ci.yml`, and gets overwritten rather than hand-maintained. See [profiles.yml constraints](#-profilesyml-constraints) below.

---

## 🔐 Required GitHub Repository Secrets

Configure the following secrets under **Repository Settings ➔ Secrets and variables ➔ Actions**:

| Secret Name | Description | Example |
|---|---|---|
| `SNOWFLAKE_ACCOUNT` | Snowflake account identifier | `xy12345.us-east-1` |
| `SNOWFLAKE_USER` | Service account username | `SVC_GITHUB_CI` |
| `SNOWFLAKE_PRIVATE_KEY` | RSA private key, raw PEM content (encrypted with a passphrase) | `-----BEGIN ENCRYPTED PRIVATE KEY-----...` |
| `SNOWFLAKE_PRIVATE_KEY_PASSPHRASE` | Passphrase for the private key above | `your-passphrase` |
| `SNOWFLAKE_ROLE` | Snowflake role used both to deploy the dbt project object *and* to execute it | `GITHUB_CI_ROLE` |
| `SNOWFLAKE_WAREHOUSE` | Snowflake virtual warehouse | `COMPUTE_WH` |
| `SNOWFLAKE_DATABASE` | Target Snowflake database | `DEMO_DB` |

The workflow also sets `SNOWFLAKE_SCHEMA` directly in its env (currently `DEMO_SCHEMA`, shared across validate/PR/prod jobs).

---

## 🧱 One-Time Snowflake Setup

### 1. Role, warehouse, database, service user

Standard Snowflake account bootstrapping (`GITHUB_CI_ROLE`, `SVC_GITHUB_CI`) — set this up per your account's usual process before wiring up the secrets above. At minimum, the service user needs the CI role as its default role, and that role needs privileges to create/deploy/execute dbt project objects in the target database and schema.

```sql
USE ROLE USERADMIN; -- or ACCOUNTADMIN

CREATE ROLE IF NOT EXISTS GITHUB_CI_ROLE;
CREATE USER IF NOT EXISTS SVC_GITHUB_CI
  DEFAULT_ROLE = GITHUB_CI_ROLE
  DEFAULT_WAREHOUSE = COMPUTE_WH
  TYPE = SERVICE;

GRANT ROLE GITHUB_CI_ROLE TO USER SVC_GITHUB_CI;
GRANT USAGE ON WAREHOUSE COMPUTE_WH TO ROLE GITHUB_CI_ROLE;
GRANT USAGE, CREATE SCHEMA ON DATABASE DEMO_DB TO ROLE GITHUB_CI_ROLE;
```

Grant `GITHUB_CI_ROLE` whatever additional privileges your dbt project actually needs (`SELECT` on sources, `CREATE TABLE`/`CREATE VIEW` in the target schema, etc.) — the above is the minimum to get a connection working.

### 2. Generate the RSA key pair

The service user authenticates via **key-pair auth**, not a password. Generate the key pair once, keep the private key secret, and register only the public key with Snowflake.

```bash
# 1. Generate a 2048-bit RSA private key, encrypted with a passphrase (PKCS#8 format)
openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out rsa_key.p8
# You'll be prompted twice to set/confirm the passphrase for this key.
# Store that passphrase in the SNOWFLAKE_PRIVATE_KEY_PASSPHRASE GitHub secret.

# 2. Derive the matching public key from it (will prompt for the passphrase above)
openssl rsa -in rsa_key.p8 -pubout -out rsa_key.pub

# 3. View both — you'll need these next
cat rsa_key.p8    # -> paste the full contents (including BEGIN/END lines)
                  #    into the SNOWFLAKE_PRIVATE_KEY GitHub secret
cat rsa_key.pub   # -> the base64 body (without BEGIN/END lines) goes into
                  #    the ALTER USER statement below
```

> Prefer no passphrase? Add `-nocrypt` to the end of the `pkcs8` command in step 1 and skip the `SNOWFLAKE_PRIVATE_KEY_PASSPHRASE` secret — but note this changes what `ci.yml` needs to pass through (see below).

Register the public key against the service user — the value is the base64 body of `rsa_key.pub`, with the `-----BEGIN/END PUBLIC KEY-----` header/footer and all newlines stripped out:

```sql
USE ROLE USERADMIN; -- or ACCOUNTADMIN

ALTER USER SVC_GITHUB_CI SET RSA_PUBLIC_KEY = 'MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA...';
```

Confirm it registered correctly by comparing fingerprints:

```sql
DESC USER SVC_GITHUB_CI;
-- check the RSA_PUBLIC_KEY_FP value
```

```bash
# Local fingerprint, for comparison against Snowflake's SHA256:... output
openssl rsa -pubin -in rsa_key.pub -outform DER | openssl dgst -sha256 -binary | openssl enc -base64
```

Once confirmed, paste `rsa_key.p8`'s full contents into the `SNOWFLAKE_PRIVATE_KEY` GitHub secret. **Do not commit `rsa_key.p8` or `rsa_key.pub` to the repo** — delete them locally once the secret is set, or generate/store them entirely outside the repo directory.

To rotate the key later, generate a new pair, run `ALTER USER ... SET RSA_PUBLIC_KEY_2 = '...'` (Snowflake supports two active keys per user for zero-downtime rotation), update the GitHub secret, verify CI still authenticates, then unset the old key with `ALTER USER ... UNSET RSA_PUBLIC_KEY`.

### 3. External Access Integration (required for `dbt_utils`)

`packages.yml` pulls `dbt-labs/dbt_utils` from the dbt Package Hub. Because dbt Projects on Snowflake executes inside Snowflake's sandbox, Snowflake needs explicit network egress permission to fetch it. Run this once as `ACCOUNTADMIN` (or an equivalent role):

```sql
-- See setup_dbt_external_access.sql for the full script
CREATE OR REPLACE NETWORK RULE dbt_network_rule
  MODE = EGRESS
  TYPE = HOST_PORT
  VALUE_LIST = ('hub.getdbt.com', 'codeload.github.com');

CREATE OR REPLACE EXTERNAL ACCESS INTEGRATION dbt_ext_access
  ALLOWED_NETWORK_RULES = (dbt_network_rule)
  ENABLED = TRUE;

GRANT USAGE ON INTEGRATION dbt_ext_access TO ROLE GITHUB_CI_ROLE;
```

If you add packages that pull from other hosts (raw GitHub URLs, etc.), extend `VALUE_LIST` accordingly. **Private git-hosted dbt packages are not supported** by dbt Projects on Snowflake.

---

## 📄 `profiles.yml` Constraints

dbt Projects on Snowflake requires:

- **No Jinja / `env_var()` templating.** `role`, `warehouse`, `database`, and `schema` must be **literal strings** — Snowflake does not render `{{ env_var(...) }}` when running a deployed project object.
- **No credentials in the file at all.** `account`, `user`, `authenticator`, `private_key_path`, etc. are unnecessary — the project executes under whichever role/session deployed it.
- **The `profile:` name in `dbt_project.yml`** (`dbt_snowflake_profile`) must exactly match the top-level key in `profiles.yml`.

Because of this, `ci.yml` renders `profiles.yml` fresh on every run from the job's secrets/env, right before each `snow dbt deploy` call:

```yaml
- name: Render profiles.yml (literal values, no Jinja)
  working-directory: dbt
  run: |
    cat > profiles.yml <<EOF
    dbt_snowflake_profile:
      target: dev
      outputs:
        dev:
          type: snowflake
          database: "$SNOWFLAKE_DATABASE"
          schema: "$SNOWFLAKE_SCHEMA"
          role: "$SNOWFLAKE_ROLE"
          warehouse: "$SNOWFLAKE_WAREHOUSE"
          threads: 4
        prod:
          ...
    EOF
```

---

## 🚀 CI/CD Pipeline Workflow Stages (`ci.yml`)

### 1. `dbt-project-validate` (all pushes and PRs)
No lasting Snowflake objects created — validates the project deploys and compiles cleanly:
- Tests the Snowflake CLI connection: `snow connection test -x`
- Ensures `DEMO_SCHEMA` exists (`CREATE SCHEMA IF NOT EXISTS`)
- Renders `profiles.yml`
- Deploys a throwaway project object:
  `snow dbt deploy "<CI_NAME>_VALIDATE" --source . --external-access-integration dbt_ext_access -x`
- Compiles it: `snow dbt execute -x "<CI_NAME>_VALIDATE" compile`
- Drops the throwaway object, even on failure

### 2. `dbt-pr-ci` (pull requests only)
- Deploys a PR-scoped, versioned project object (`DBT_CI_<PR_number>`)
- Runs: `snow dbt execute -x "<CI_NAME>" build --select "state:modified+" --defer --state prod`
- Tears the object down afterward

### 3. `dbt-deploy-prod` (push to `main` only)
- Gated behind a GitHub `prod` Environment + concurrency group (no overlapping prod deploys)
- Deploys/updates the **persistent** production project object (`DBT_PROD_PROJECT`)
- Runs: `snow dbt execute -x "DBT_PROD_PROJECT" build --target prod`
- No manifest artifact upload/download needed — Snowflake stores run history, logs, and the DAG for the object natively; state for PR defer/select comes from that object directly

---

## 🛠️ Local Development

Local iteration uses the same **Snowflake CLI** as CI — no separate local dbt install required:

```bash
# Authenticate once (interactive or key-pair, per your snow CLI config)
snow connection add

cd dbt

# Deploy your own personal-scoped project object for iteration
snow dbt deploy "DBT_DEV_<your_name>" --source . --external-access-integration dbt_ext_access

# Compile / build / test against it
snow dbt execute "DBT_DEV_<your_name>" compile
snow dbt execute "DBT_DEV_<your_name>" build --target dev

# Clean up when done
snow dbt drop "DBT_DEV_<your_name>"
```

`profiles.yml` for local use follows the same [constraints](#-profilesyml-constraints) as CI — literal `role`/`warehouse`/`database`/`schema`, no credentials, no Jinja.