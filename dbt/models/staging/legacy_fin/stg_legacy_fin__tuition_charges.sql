with

source as (
    select * from {{ source('legacy_fin', 'tuition_charges') }}
),

latest as (
    select *
    from source
    qualify row_number() over (
        partition by charge_id
        order by timestamp(updated_at) desc, _ingested_at desc
    ) = 1
),

final as (
    select
        int(charge_id)                        as charge_id,
        int(student_id)                       as student_id,
        upper(trim(term_id))                            as term_id,
        upper(trim(charge_type))                        as charge_type,
        cast(amount as decimal(12, 2))                   as amount,          -- reversals are negative in the source
        date(charge_date)                        as charge_date,
        upper(trim(is_reversal)) = 'Y'                  as is_reversal,
        timestamp(updated_at)                 as updated_at,
        _ingested_at
    from latest
)

select * from final
