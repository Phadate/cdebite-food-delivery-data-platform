{% macro latest_by_key(relation, key_columns, order_columns, output_columns) -%}
select
  {{ output_columns | join(', ') }}
from {{ relation }}
qualify row_number() over (
  partition by {{ key_columns | join(', ') }}
  order by
    {%- for column in order_columns %}
    {{ column }} desc nulls last{% if not loop.last %},{% endif %}
    {%- endfor %}
) = 1
{%- endmacro %}
