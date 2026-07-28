-- migration_version: V003
-- description: Create base database objects and register migration version 1.0.0

CREATE DATABASE IF NOT EXISTS demo_db_2;

CREATE SCHEMA IF NOT EXISTS demo_db_2.demo_schema;

USE DATABASE demo_db_2;
USE SCHEMA demo_db_2.demo_schema;

Create TABLE IF NOT EXISTS demo_db_2.demo_schema.demo_table3 (
	id INT,
	name STRING,
	created_at TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

delete from demo_db_2.demo_schema.demo_table3 where id > 0 and id < 21;

CREATE TABLE IF NOT EXISTS demo_db_2.demo_schema.demo_table (
    id INT,
    name STRING,
    created_at TIMESTAMP
);

CREATE TABLE IF NOT EXISTS demo_db_2.demo_schema.demo_table1 (
    id INT,
    name STRING,
    created_at TIMESTAMP
);
