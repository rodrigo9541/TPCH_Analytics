with orders as (
    select * from {{ ref('stg_tpch__orders') }}
),

lineitems as (
    select * from {{ ref('stg_tpch__lineitems') }}
),

order_items as (
    select
        li.order_key,
        li.part_key,
        li.supplier_key,
        li.line_number,
        li.quantity,
        li.extended_price,
        li.discount_percentage,
        li.tax_rate,
        li.return_flag,
        li.line_status,
        li.ship_date,
        li.commit_date,
        li.receipt_date,
        li.ship_mode,
        o.customer_key,
        o.order_date,
        o.order_status,
        o.order_priority,
        {{ calculate_line_revenue('li.extended_price', 'li.discount_percentage') }}
            as line_revenue,
        {{ calculate_line_revenue('li.extended_price', 'li.discount_percentage') }}
            * (1 + li.tax_rate)
            as line_revenue_with_tax
    from lineitems li
    inner join orders o on li.order_key = o.order_key
)

select * from order_items
