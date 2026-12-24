# ADR 0002: CQRS with Command Bus and Query Bus

## Context

Domain mutations must have one transaction boundary, one validation path and a
consistent audit trail. Operational tables are the source of truth; we do not want an
event-sourced replay architecture or mutations spread through controllers.

## Decision

- Writes dispatch commands through `CommandBus.dispatch(Klass, **kwargs)`; reads for
  dashboards and lists use `QueryBus.ask(Klass, **kwargs)`.
- Commands inherit `ApplicationCommand`, keep writes inside `write_transaction`
  (`OmniModa::TenantRls.write_transaction` when a tenant context is current), and return
  `Result = Data.define(...)` values with expected validation failures.
- Domain commands live in `lib/<context>/commands`, typed errors in
  `lib/<context>/errors.rb`, infrastructure commands in `app/commands`, and read models
  in `app/queries`.
- Commands validate ownership through tenant-scoped lookups and never trust IDs from
  params across tenants. Side effects are explicit and emitted inside the same
  transaction as the write.
- Complex reads use PostgreSQL CTEs in `ApplicationQuery` with named binds and
  `sanitize_with_fragments`; simple reads may use scopes inside the tenant context.
- Controllers never call `create!`, `update!`, `save!` or `destroy!` directly;
  `bin/ci_controller_writes` enforces this.

## Consequences

- Every command called directly in specs must run inside `within_tenant` (and a branch
  scope when it touches branch data).
- `bin/ci_architecture_audit` checks that commands record their domain event and that
  event types belong to the topic allowlist.
