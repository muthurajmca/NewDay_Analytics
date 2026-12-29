{#
  Q10: persisted test outcomes as data.

  Tests run with store_failures=true write one table per failing test under the
  audit schemas. This model harvests every such table into one reporting table
  (test_name, failure_rows, audit_schema) via the render_dq_test_results_sql
  macro, which discovers tables through information_schema so the same SQL
  works on any warehouse that exposes information_schema. When nothing failed it still produces an
  empty-but-typed table - "all green" must be a reportable state, not an error.
#}

{{ render_dq_test_results_sql() }}
