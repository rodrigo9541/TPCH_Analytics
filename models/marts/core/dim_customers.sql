with customers as (
    select * from {{ ref('stg_tpch__customers') }}
),

nations as (
    select * from {{ ref('stg_tpch__nations') }}
),

regions as (
    select * from {{ ref('stg_tpch__regions') }}
),

customer_summary as (
    select * from {{ ref('int_customer_order_summary') }}
),

final as (
    select
        {{ dbt_utils.generate_surrogate_key(['c.customer_key']) }} as customer_sk,
        c.customer_key,
        c.customer_name,
        c.market_segment,
        c.account_balance,
        c.phone_number,
        n.nation_name,
        r.region_name,
        coalesce(cs.total_orders, 0)   as total_orders,
        coalesce(cs.total_revenue, 0)  as lifetime_revenue,
        cs.first_order_date,
        cs.most_recent_order_date
    from customers c
    left join nations n          on c.nation_key = n.nation_key
    left join regions r          on n.region_key = r.region_key
    left join customer_summary cs on c.customer_key = cs.customer_key
)

select * from final
