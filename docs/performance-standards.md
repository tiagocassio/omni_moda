# Performance standards

This contract applies to every read model, dashboard, list and panel that queries
tenant or branch data. Measure before and after in the same scope; do not optimize
from intuition or from a single unscoped query.

## Measurement protocol

- Run measurements as the application role `omni_moda_app` (`NOSUPERUSER NOBYPASSRLS`),
  inside `OmniModa::TenantContext.with`, so RLS policies are part of the measured path.
- Wrap reads in `ActiveRecord::Base.uncached`; the query cache is not tenant-aware and
  must not hide queries or leak rows between contexts.
- Count SQL with `ActiveSupport::Notifications.subscribed(..., "sql.active_record")`;
  ignore `SCHEMA` queries and cached payloads. Keep budgets in specs with
  `sql.active_record`, never as graph screenshots.
- Measure the same endpoint scope before and after (same filters, same tenant/branch
  scope, same data shape). For volume tests, create data inside a transaction that is
  rolled back after measuring, or use database cleaner as in the spec suite.
- A query budget must stay constant as rows grow: adding ten products may not add ten
  queries. Current budgets live in `spec/queries/query_budget_spec.rb`.

## Query shape rules

- Dashboards and filtered lists use one CTE query per aggregate instead of per-row
  queries. CTE SQL lives in `app/queries/` and passes through
  `ApplicationQuery.sanitize_with_fragments` with named binds.
- Never load rows in a loop and query per row. Use `includes`/`preload` when hydrating
  associations; eager load only what the response renders.
- Keep SQL sargable: avoid wrapping leading wildcard patterns when an index is
  expected, use parameterized predicates and check indexes for each filter.
- Prefer a materialized snapshot/read model when a panel would recompute the same
  aggregate on every request; parity and freshness must be tested when a snapshot is
  introduced.
- Inspect a suspicious plan with `EXPLAIN (ANALYZE, BUFFERS)` under the real RLS role
  and tenant/branch scope. Record the before/after plan in the PR description.

## Index and migration policy

- New indexes on large tables use `algorithm: :concurrently` with
  `disable_ddl_transaction!` and an existence guard; never lock a production table for
  a plain `add_index` once data exists.
- Every tenant/branch-scoped index includes `tenant_id` (and `branch_id` when the
  table is branch-scoped) in the leading position.
- Add CHECK constraints and NOT NULL at the schema level for invariants that protect
  integrity; `db/structure.sql` is the canonical schema.

## Budgets and gates

- `StorefrontCatalog` and `AdminProductCatalog` keep a constant query count under
  `OmniModa::TenantContext.with(tenant)` and `ActiveRecord::Base.uncached`.
- A performance change must include the before/after measurement and the query-budget
  spec update in the same commit.
- `bin/ci_architecture_audit` and `bin/ci_controller_writes` are required in CI along
  with the RSpec suite. Do not disable a performance test to land a change.
