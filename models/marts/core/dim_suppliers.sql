with suppliers as (
    select * from {{ ref('stg_tpch__suppliers') }}
),

nations as (
    select * from {{ ref('stg_tpch__nations') }}
),

regions as (
    select * from {{ ref('stg_tpch__regions') }}
),

final as (
    select
        {{ dbt_utils.generate_surrogate_key(['s.supplier_key']) }} as supplier_sk,
        s.supplier_key,
        s.supplier_name,
        s.account_balance,
        s.phone_number,
        n.nation_name,
        r.region_name
    from suppliers s
    left join nations n on s.nation_key = n.nation_key
    left join regions r on n.region_key = r.region_key
)

select * from final
