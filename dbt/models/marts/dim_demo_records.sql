with base as (
    select * from {{ ref('stg_demo_table_0') }}
    union all
    select * from {{ ref('stg_demo_table_1') }}
    union all
    select * from {{ ref('stg_demo_table_2') }}
),

deduped as (
    select
        record_id,
        record_name,
        source_table,
        created_timestamp,
        row_number() over (
            partition by record_id
            order by created_timestamp desc nulls last
        ) as row_num
    from base
)

select
    record_id,
    record_name,
    source_table,
    created_timestamp,
    current_timestamp() as processed_at
from deduped
where row_num = 1
