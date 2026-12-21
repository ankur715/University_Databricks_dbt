{# Surrogate key from shared/MART_SPEC.md. Same function as Track A; nulls become '~'. #}
{% macro key_hash(columns) -%}
    {{ target.database }}.ops.key_hash(concat_ws('|'
        {%- for col in columns %}, coalesce(cast({{ col }} as string), '~'){% endfor -%}
    ))
{%- endmacro %}
