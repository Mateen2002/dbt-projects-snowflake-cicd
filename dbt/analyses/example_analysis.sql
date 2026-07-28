-- Example ad-hoc analysis query
-- Analyses are compiled to SQL in target/compiled but not executed on the target database by dbt run

select
    source_table,
    count(distinct record_id) as total_records,
    max(created_timestamp) as latest_created
from {{ ref('fct_demo_summary') }}
group by 1
