{# Parse a free-text legacy date (ISO, US, Oracle DD-MON-YYYY, YYYYMMDD). Anything invalid or out of range is null. #}
{% macro parse_legacy_date(column, min_date='1900-01-02', max_date='2100-12-31') -%}
    {%- set raw = 'trim(' ~ column ~ ')' -%}
    {%- set parsed -%}
        cast(coalesce(
            try_to_timestamp({{ raw }}, 'yyyy-MM-dd'),
            try_to_timestamp({{ raw }}, 'MM/dd/yyyy'),
            try_to_timestamp(concat(substr({{ raw }}, 1, 3), upper(substr({{ raw }}, 4, 1)), lower(substr({{ raw }}, 5))), 'dd-MMM-yyyy'),
            try_to_timestamp({{ raw }}, 'yyyyMMdd')
        ) as date)
    {%- endset -%}
    if({{ parsed }} between date'{{ min_date }}' and date'{{ max_date }}', {{ parsed }}, null)
{%- endmacro %}
