# ADR 0004: Platform-scoped outbox

## Context

Some events are platform-wide and do not belong to any tenant (schema/catalog
reference changes, platform announcements, cross-tenant administrative actions).
Putting them in the tenant outbox would force fake tenant IDs and break the tenant
RLS boundary.

## Decision

- Add global append-only `platform_events` and `platform_outbox_messages` tables with
  no `tenant_id`, no RLS and the same status/claim/retry fields as the tenant outbox.
- `RecordGlobalPlatformEvent` runs in a plain AR transaction (never requires tenant
  context), computes the next version per platform aggregate, appends the event and
  creates the pending outbox row.
- `EventEnvelope.from_platform_event` emits an envelope with `tenant_id: nil` and
  `branch_id: nil`; `PlatformOutboxPublisher` publishes it with topic/event allowlist
  validation and the same claim/retry semantics.
- `PlatformEventConsumer` is the non-tenant consumer base; it takes idempotency locks,
  records `kafka_processed_events` and never opens `TenantContext`. Platform topics
  routed to it are declared in `karafka.rb`.
- `PublishOutboxMessagesJob` invokes `PlatformOutboxPublisher.publish_pending!` before
  the tenant publisher; both are safe to overlap.

## Consequences

- Platform events are global, so handlers must not query tenant tables without an
  explicit tenant context.
- Tenant outbox and platform outbox share operational patterns but are intentionally
  separate tables/publishers so RLS and per-tenant FIFO ordering remain intact.
