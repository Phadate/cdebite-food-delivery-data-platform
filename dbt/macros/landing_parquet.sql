{% macro landing_parquet(source_name, dataset_name) -%}
with landing_files as (
  select
    *,
    _metadata.file_path as _source_file_path,
    current_timestamp() as _bronze_loaded_at
  from read_files(
    'abfss://{{ var("landing_container") }}@{{ env_var("AZURE_STORAGE_ACCOUNT_NAME", "replace-with-storage-account") }}.dfs.core.windows.net/{{ source_name }}/{{ dataset_name }}/',
    format => 'parquet',
    pathGlobFilter => '*.parquet'
  )
)
select *
from landing_files
{% if is_incremental() %}
where not exists (
  select 1
  from {{ this }} as existing
  where existing._source_file_path = landing_files._source_file_path
)
{% endif %}
{%- endmacro %}
