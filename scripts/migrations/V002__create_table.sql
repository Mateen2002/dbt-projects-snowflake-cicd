-- migration_version: V002
-- description: Create base database objects and register migration version

CREATE DATABASE IF NOT EXISTS demo_db_1;

CREATE SCHEMA IF NOT EXISTS demo_db_1.demo_schema;

USE DATABASE demo_db_1;
USE SCHEMA demo_db_1.demo_schema;

Create TABLE IF NOT EXISTS demo_db_1.demo_schema.demo_table3 (
	id INT,
	name STRING,
	created_at TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);
