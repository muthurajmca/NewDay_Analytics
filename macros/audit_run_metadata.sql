{#
  Q10: on-run-end audit hook.

  Every dbt invocation appends one row to dq.dq_run_audit. Advantage: the
  data quality framework gains a run-history table for free - trend lines such
  as "test failures per run over time" or "last successful build" come straight
  from SQL rather than scraping CI logs. DDL is deliberately plain (varchar /
  timestamp) so it executes identically on any warehouse target we run against.
#}
{% macro audit_run_metadata() %}
    {%- set audit_rel = api.Relation.create(
          database=target.database,
          schema='dq',
          identifier='dq_run_audit') -%}
    {% set ddl %}
        create table if not exists {{ audit_rel }} (
            invocation_id   varchar,
            run_started_at  timestamp,
            command_name    varchar,
            target_type     varchar,
            dbt_version      varchar
        )
    {% endset %}
    {% do run_query(ddl) %}
    {% set insert %}
        insert into {{ audit_rel }}
        values (
            '{{ invocation_id }}',
            '{{ run_started_at.strftime("%Y-%m-%d %H:%M:%S") }}',
            '{{ flags.WHICH | default("build") }}',
            '{{ target.type }}',
            '{{ dbt_version }}'
        )
    {% endset %}
    {% do run_query(insert) %}
{% endmacro %}
