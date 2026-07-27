{% snapshot orders_snapshot %}

{{
    config(
      target_database=env_var('SNOWFLAKE_DATABASE', 'DEMO_DB'),
      target_schema=env_var('SNOWFLAKE_SCHEMA', 'DBT_DEV'),
      unique_key='id',
      strategy='timestamp',
      updated_at='updated_at',
    )
}}

select
    1 as id,
    'PENDING' as status,
    100.00 as amount,
    current_timestamp() as updated_at

{% endsnapshot %}
