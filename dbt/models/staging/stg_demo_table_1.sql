with source as (
    select * from {{ source('demo_db', 'demo_table_1') }}
),

renamed as (
    select
        id as record_id,
        name as record_name,
        created_at as created_timestamp,
        'demo_table_1' as source_table
    from source
)

select * from renamed