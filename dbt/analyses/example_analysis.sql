-- Example ad-hoc analysis query
-- Analyses are compiled to SQL in target/compiled but not executed on the target database by dbt run

select
    count(distinct customer_id) as total_customers,
    max(updated_at) as latest_update
from {{ ref('dim_customers') }}
