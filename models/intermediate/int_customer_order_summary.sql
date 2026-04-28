with order_items as (
    select * from {{ ref('int_order_items_enriched') }}
),

customers as (
    select * from {{ ref('stg_tpch__customers') }}
),

nations as (
    select * from {{ ref('stg_tpch__nations') }}
),

customer_orders as (
    select
        oi.customer_key,
        c.customer_name,
        c.market_segment,
        c.account_balance,
        n.nation_name,
        count(distinct oi.order_key)  as total_orders,
        sum(oi.line_revenue)          as total_revenue,
        min(oi.order_date)            as first_order_date,
        max(oi.order_date)            as most_recent_order_date
    from order_items oi
    inner join customers c on oi.customer_key = c.customer_key
    inner join nations n on c.nation_key = n.nation_key
    group by 1, 2, 3, 4, 5
)

select * from customer_orders
