with order_items as (
    select * from {{ ref('int_order_items_enriched') }}
),

customers as (
    select * from {{ ref('stg_tpch__customers') }}
),

nations as (
    select * from {{ ref('stg_tpch__nations') }}
),

regions as (
    select * from {{ ref('stg_tpch__regions') }}
),

final as (
    select
        n.nation_name,
        r.region_name,
        date_trunc('month', oi.order_date)  as order_month,
        count(distinct oi.order_key)         as total_orders,
        sum(oi.line_revenue)                 as total_revenue,
        sum(oi.quantity)                     as total_quantity
    from order_items oi
    inner join customers c on oi.customer_key = c.customer_key
    inner join nations n   on c.nation_key = n.nation_key
    inner join regions r   on n.region_key = r.region_key
    group by 1, 2, 3
)

select * from final
