-- Fails if any order has zero or negative total revenue,
-- which would indicate a broken discount or data issue.
select
    order_key,
    total_revenue
from {{ ref('fct_orders') }}
where total_revenue <= 0
