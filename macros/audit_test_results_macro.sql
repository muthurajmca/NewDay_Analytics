{#
  Q10: compile-time helper used by dq.dq_test_results.

  When tests run with store_failures=true, dbt writes one table per failing
  test into the `<schema>_dbt_test__audit` schemas. This macro finds those
  tables through information_schema (portable across engines) and
  returns a single UNION ALL statement with (test_name, failure_rows) for every
  harvested test. When nothing failed (or tests have not run yet) it returns an
  empty stub with the identical column shape, so the dq model always builds -
  a green run must still be reportable, not an error.
#}
{% macro render_dq_test_results_sql() %}
    {%- set relations = [] -%}
    {%- if execute -%}
        {%- set audit_schema_suffix = '_dbt_test__audit' -%}
        {# Prefix exclusion avoids backslash/ESCAPE LIKE patterns entirely:
           Snowflake treats '\' literally in string literals and parses the
           ESCAPE clause differently, which broke this discovery query there.
           left() prefix comparisons are portable across DuckDB/Snowflake and
           skip our own dq_/raw_ objects while keeping auto-generated audit
           test tables in scope. #}
        {%- set found = run_query(
              "select table_schema, table_name from information_schema.tables "
              ~ "where (lower(table_schema) like '%" ~ audit_schema_suffix | lower ~ "%' "
              ~ "or lower(table_schema) = '" ~ target.schema | lower ~ "' "
              ~ "or lower(table_schema) = 'dq') "
              ~ "and left(lower(table_name), 3) <> 'dq_' "
              ~ "and left(lower(table_name), 4) <> 'raw_'"
          ) -%}
        {%- for row in found.rows -%}
            {%- set rel = api.Relation.create(
                  database=target.database,
                  schema=row['table_schema'],
                  identifier=row['table_name']) -%}
            {%- do relations.append(rel) -%}
        {%- endfor -%}
    {%- endif -%}

    {%- if relations | length == 0 -%}
        select cast(null as varchar) as test_name,
               cast(0 as bigint)    as failure_rows,
               cast(null as varchar) as audit_schema
        where 1=0
    {%- else -%}
        {%- set selects = [] -%}
        {%- for rel in relations -%}
            {%- do selects.append(
                  "select '" ~ rel.identifier ~ "' as test_name, "
                  ~ "count(*) as failure_rows, '" ~ rel.schema ~ "' as audit_schema "
                  ~ "from " ~ rel) -%}
        {%- endfor -%}
        {{ selects | join('\nunion all\n') }}
    {%- endif -%}
{% endmacro %}
