-- One-time setup for GitHub Actions Snowflake service account (RSA key-pair auth).
-- Run as ACCOUNTADMIN (or a role with USER/ROLE admin privileges).
--
-- 1) Generate keys locally:
--    openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out rsa_key.p8 -nocrypt
--    openssl rsa -in rsa_key.p8 -pubout -out rsa_key.pub
--
-- 2) Extract the public key body for RSA_PUBLIC_KEY (no header/footer, single line):
--    grep -v "BEGIN PUBLIC KEY" rsa_key.pub | grep -v "END PUBLIC KEY" | tr -d '\n'
--
-- 3) Store the private key (rsa_key.p8) in GitHub secret SNOWFLAKE_PRIVATE_KEY
--    (paste PEM as-is, or base64-encode the file for the secret).

USE ROLE ACCOUNTADMIN;

CREATE ROLE IF NOT EXISTS GITHUB_CI_ROLE
  COMMENT = 'Role used by GitHub Actions CI/CD service account';

CREATE WAREHOUSE IF NOT EXISTS COMPUTE_WH
  WAREHOUSE_SIZE = 'XSMALL'
  AUTO_SUSPEND = 60
  AUTO_RESUME = TRUE;

CREATE USER IF NOT EXISTS SVC_GITHUB_CI
  DISPLAY_NAME = 'GitHub CI Service Account'
  COMMENT = 'Service account for GitHub Actions RSA authentication'
  RSA_PUBLIC_KEY = 'YOUR_RSA_PUBLIC_KEY_HERE'
  DEFAULT_WAREHOUSE = COMPUTE_WH
  DEFAULT_ROLE = GITHUB_CI_ROLE
  TYPE = SERVICE;

GRANT USAGE ON WAREHOUSE COMPUTE_WH TO ROLE GITHUB_CI_ROLE;
GRANT CREATE DATABASE ON ACCOUNT TO ROLE GITHUB_CI_ROLE;
GRANT CREATE SCHEMA ON ACCOUNT TO ROLE GITHUB_CI_ROLE;
GRANT CREATE TABLE ON ACCOUNT TO ROLE GITHUB_CI_ROLE;
GRANT USAGE ON DATABASE Version_REGISTRY TO ROLE GITHUB_CI_ROLE;
GRANT ALL ON SCHEMA Version_REGISTRY.SNOWFLAKE_HISTORY TO ROLE GITHUB_CI_ROLE;
GRANT ALL ON TABLE Version_REGISTRY.SNOWFLAKE_HISTORY.DBT_VERSIONS TO ROLE GITHUB_CI_ROLE;

GRANT ROLE GITHUB_CI_ROLE TO USER SVC_GITHUB_CI;

ALTER USER SVC_GITHUB_CI SET DEFAULT_ROLE = GITHUB_CI_ROLE;
