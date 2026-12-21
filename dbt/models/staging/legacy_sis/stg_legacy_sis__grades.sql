with

source as (
    select * from {{ source('legacy_sis', 'grades') }}
),

latest as (
    select *
    from source
    qualify row_number() over (
        partition by enrollment_id
        order by timestamp(updated_at) desc, _ingested_at desc
    ) = 1
),

final as (
    select
        int(enrollment_id)                as enrollment_id,
        nullif(upper(trim(grade_letter)), '')       as grade_letter,
        -- kept for reconciliation against legacy reports only; marts use seeds/grade_scale.csv
        cast(grade_points as decimal(3, 2))          as grade_points_legacy,
        timestamp(posted_at)              as posted_at,
        timestamp(updated_at)             as updated_at,
        _ingested_at
    from latest
)

select * from final
