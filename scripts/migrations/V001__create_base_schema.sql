-- migration_version: V001
-- description: Create base database objects and register migration version

CREATE DATABASE IF NOT EXISTS demo_db;

CREATE SCHEMA IF NOT EXISTS demo_db.demo_schema;

USE DATABASE demo_db;
USE SCHEMA demo_db.demo_schema;

CREATE TABLE IF NOT EXISTS demo_db.demo_schema.demo_table_0 (
	id INT,
	name STRING,
	created_at TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

Create TABLE IF NOT EXISTS demo_db.demo_schema.demo_table_1 (
	id INT,
	name STRING,
	created_at TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

Create TABLE IF NOT EXISTS demo_db.demo_schema.demo_table_2 (
	id INT,
	name STRING,
	created_at TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

Create TABLE IF NOT EXISTS demo_db.demo_schema.demo_table_3 (
	id INT,
	name STRING,
	created_at TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

DROP TABLE IF EXISTS demo_db.demo_schema.demo_table_3;
