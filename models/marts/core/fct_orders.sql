with orders as (
    select * from {{ ref('stg_tpch__orders') }}
),

order_items as (
    select * from {{ ref('int_order_items_enriched') }}
),

order_agg as (
    select
        order_key,
        sum(line_revenue)          as total_revenue,
        sum(line_revenue_with_tax) as total_revenue_with_tax,
        sum(quantity)              as total_quantity,
        count(line_number)         as line_item_count
    from order_items
    group by 1
),

final as (
    select
        {{ dbt_utils.generate_surrogate_key(['o.order_key']) }} as order_sk,
        o.order_key,
        o.customer_key,
        o.order_date,
        o.order_status,
        o.order_priority,
        o.clerk,
        agg.total_revenue,
        agg.total_revenue_with_tax,
        agg.total_quantity,
        agg.line_item_count
    from orders o
    inner join order_agg agg on o.order_key = agg.order_key
)

select * from final
