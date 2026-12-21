with

source as (
    select * from {{ source('legacy_fin', 'tuition_payments') }}
),

latest as (
    select *
    from source
    qualify row_number() over (
        partition by payment_id
        order by timestamp(updated_at) desc, _ingested_at desc
    ) = 1
),

final as (
    select
        int(payment_id)                       as payment_id,
        int(student_id)                       as student_id,
        upper(trim(term_id))                            as term_id,
        cast(amount as decimal(12, 2))                   as amount,
        upper(trim(payment_method))                     as payment_method,  -- CARD / ACH / AID / CHECK
        date(payment_date)                       as payment_date,
        timestamp(updated_at)                 as updated_at,
        _ingested_at
    from latest
)

select * from final
