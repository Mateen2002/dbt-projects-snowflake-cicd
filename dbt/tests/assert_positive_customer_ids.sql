-- Singular test: returns records where customer_id is <= 0
-- A passing test returns zero rows.

select
    customer_id
from {{ ref('stg_customers') }}
where customer_id <= 0
