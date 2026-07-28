with table_0 as (
    select * from {{ ref('stg_demo_table_0') }}
),

table_1 as (
    select * from {{ ref('stg_demo_table_1') }}
),

combined as (
    select
        record_id,
        record_name,
        'demo_table_0' as source_table,
        created_timestamp
    from table_0

    union all

    select
        record_id,
        record_name,
        'demo_table_1' as source_table,
        created_timestamp
    from table_1
)

select
    record_id,
    record_name,
    source_table,
    created_timestamp,
    current_timestamp() as processed_at
from combined
