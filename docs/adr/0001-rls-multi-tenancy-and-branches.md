# ADR 0001: RLS multi-tenancy and branches

## Context

OmniModa sells to stores that may have one headquarters and multiple branches. Every
tenant and branch boundary must fail closed in the database, including jobs, Kafka
consumers and maintenance tasks, while single-store customers keep a default branch
without extra setup.

## Decision

- Use PostgreSQL Row-Level Security with a forced `tenant_isolation` policy on every
  tenant table. The application role is `omni_moda_app` with `NOSUPERUSER NOBYPASSRLS`.
- Session variables are `app.current_tenant_id` (always required),
  `app.current_scope` (`tenant` or `branch`) and `app.current_branch_ids`
  (comma-separated allowed branch IDs; empty means fail-closed for branch scope).
- `OmniModa::TenantContext` owns context switching; `TenantScopeConnection` sets the
  GUCs (session SET for reads, SET LOCAL inside transactions for writes).
- `branches` belongs to a tenant and is created automatically as the headquarters
  branch when a tenant is created. Branch-scoped operational tables
  (`product_variants`, `social_posts`, `membership_branches`) carry `branch_id` and
  use composite policies enforcing tenant AND branch scope.
- Tenant-wide catalog rows (`products`, `memberships`, `domain_events`,
  `outbox_messages`) remain tenant-scoped. `domain_events` metadata and the Kafka
  envelope carry an optional `branch_id` for traceability.
- Branch access is narrowed in the controller after membership resolution using
  `membership_branches`; storefront and platform super admin paths stay tenant-wide.

## Consequences

- Missing tenant context returns zero rows; missing branch assignment in branch scope
  also returns zero rows.
- `roles` allows global system templates (`tenant_id IS NULL`) plus tenant-scoped
  roles; `permissions` and `permission_actions` are global reference tables.
- New tenant tables must call `OmniModa::TenantRlsPolicies.enable!`; branch tables
  must be registered in `BRANCH_SCOPED_TABLES` and expose `branch_id`.
