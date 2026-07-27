with source_data as (
    select
        1 as customer_id,
        'Alice' as first_name,
        'Smith' as last_name,
        'alice@example.com' as email
    union all
    select
        2 as customer_id,
        'Bob' as first_name,
        'Jones' as last_name,
        'bob@example.com' as email
)

select
    customer_id,
    first_name,
    last_name,
    email,
    current_timestamp() as updated_at
from source_data
