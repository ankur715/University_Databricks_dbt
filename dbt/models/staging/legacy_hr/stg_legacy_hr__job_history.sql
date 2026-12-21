with

source as (
    select * from {{ source('legacy_hr', 'job_history') }}
),

latest as (
    select *
    from source
    qualify row_number() over (
        partition by job_history_id
        order by timestamp(updated_at) desc, _ingested_at desc
    ) = 1
),

final as (
    select
        int(job_history_id)                   as job_history_id,
        int(employee_id)                      as employee_id,
        int(department_id)                    as department_id,
        int(position_id)                      as position_id,
        date(effective_date)                     as effective_date,
        date(end_date)                           as end_date,
        upper(trim(change_reason))                      as change_reason,
        timestamp(updated_at)                 as updated_at,
        _ingested_at
    from latest
)

select * from final
