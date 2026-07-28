-- Singular test: returns records where record_id is <= 0
-- A passing test returns zero rows.

select
    record_id
from {{ ref('stg_demo_table_0') }}
where record_id <= 0
