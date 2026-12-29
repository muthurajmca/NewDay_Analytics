{#
  Q10: reusable GENERIC tests.

  Written in-repo rather than pulling dbt_utils: the build must work offline
  and on any adapter, and reviewers can read every assertion in plain SQL.
  Each test returns failing rows only - dbt handles severity, storing failures,
  and reporting.
#}

{#
  Column must never be negative. Used for monetary/quantity measures where a
  negative value indicates a broken upstream contract rather than a legitimate
  credit/refund representation (refunds would be explicit signed columns).
#}
{% test not_negative(model, column_name) %}

    select *
    from {{ model }}
    where {{ column_name }} < 0

{% endtest %}


{#
  Column value must lie within [min_value, max_value] inclusive. Example:
  margin_percent between 0 and 100. Reusable on any model/column.
#}
{% test between_values(model, column_name, min_value, max_value) %}

    select *
    from {{ model }}
    where {{ column_name }} < {{ min_value }}
       or {{ column_name }} > {{ max_value }}

{% endtest %}


{#
  The combination of the given columns must be unique (composite-key check the
  built-in unique test cannot express). Used for report grains like
  (category, month) and (customer, category) - protecting the grain is the
  cheapest possible regression test for fan-out bugs.
#}
{% test unique_combination_of_columns(model, combination_of_columns) %}

    with duplicated as (
        select
            {{ combination_of_columns | join(', ') }},
            count(*) as occurrence_count
        from {{ model }}
        group by {{ combination_of_columns | join(', ') }}
        having count(*) > 1
    )
    select *
    from duplicated

{% endtest %}


{#
  Ratio/share columns must sum to 1 (within tolerance) for each partition.
  Partition columns may be empty for a global share. Directly validates Q2/Q4
  "percentage distribution" outputs: if shares stop summing to one, the mart
  drifted from total revenue.
#}
{% test ratio_sums_to_one(model, column_name, partition_by=[], tolerance=0.000001) %}

    with totals as (
        select
            {% if partition_by | length > 0 %}
                {{ partition_by | join(', ') }},
            {% endif %}
            sum({{ column_name }}) as ratio_sum
        from {{ model }}
        {% if partition_by | length > 0 %}
            group by {{ partition_by | join(', ') }}
        {% endif %}
    )
    select *
    from totals
    where abs(ratio_sum - 1) > {{ tolerance }}

{% endtest %}


{#
  Every row flagged as expected_review=true by the business rules must carry a
  non-empty review_reason, and unflagged rows must not claim a rule breach.
  This keeps flag/reason logic from drifting apart as rules evolve.
#}
{% test flag_reason_consistency(model, flag_column, reason_column, null_reason='source_value_missing') %}

    select *
    from {{ model }}
    where
        ({{ flag_column }} and ({{ reason_column }} is null or {{ reason_column }} = 'none'))
        or (not {{ flag_column }} and {{ reason_column }} not in ('none', '{{ null_reason }}'))

{% endtest %}
