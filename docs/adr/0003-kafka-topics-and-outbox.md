# ADR 0003: Kafka topics, transactional outbox and consumer policy

## Context

Domain events integrate search, workers and future products without coupling HTTP
requests to Kafka availability. Delivery is at-least-once; consumers must dedupe.
Topics need an explicit contract so typos and accidental consumers do not silently
create operational debt.

## Decision

- Kafka runs in KRaft mode (`apache/kafka:4.3.1`) with internal listener `kafka:9092`
  and host port `29093`. `OmniModa::KafkaTopics` is the single source of truth:
  `EVENT_TO_TOPIC`, `ROUTED`, `PUBLISH_ONLY` and `ALL` are explicit allowlists.
- Event types are hyphen-separated ASCII and equal their topic name. An unmapped
  event type raises `OmniModa::Errors::UnknownEventType` in `RecordDomainEvent`,
  `RecordGlobalPlatformEvent`, `OutboxPublisher` and `PlatformOutboxPublisher`.
- `RecordDomainEvent` runs inside the write transaction, computes the next aggregate
  version through the PostgreSQL SECURITY DEFINER function
  `next_domain_event_version` (advisory xact lock per aggregate), appends an immutable
  `DomainEvent` and creates a pending `OutboxMessage` with the serialized envelope.
- `OutboxPublisher` sweeps each tenant under `OmniModa::TenantContext`, claims with
  `FOR UPDATE SKIP LOCKED`, sends synchronously with `Karafka.producer.produce_sync`,
  records `kafka_sent_at`, reclaims stale `publishing` claims and retries failed rows
  with backoff up to `OUTBOX_MAX_PUBLISH_ATTEMPTS`.
- `PublishOutboxMessagesJob` runs every minute via Solid Queue recurring tasks and
  publishes the platform pipeline before the tenant pipeline.
- `ApplicationConsumer` reads `message.raw_payload`, opens the tenant (and branch, when
  the envelope carries `branch_id`) context, takes a per-event `pg_advisory_xact_lock`,
  skips already-seen events and records `KafkaProcessedEvent` in the same transaction
  as the handler. Poison envelopes are logged and marked consumed.
- Consumers are only added for topics in `ROUTED`; publish-only topics have no
  placeholder consumer. A new consumer requires an ADR update or a route change with
  an handler; a new event type requires adding it to `KafkaTopics` and creating its
  topic with `bin/kafka_create_topics`.

## Consequences

- A crash after `produce_sync` can duplicate; consumers dedupe by `event_id`.
- `kafka_processed_events` is global (idempotency keyed by event UUID, topic and
  consumer group) and intentionally has no RLS.
- `bin/ci_architecture_audit` checks event types outside the allowlist; branch and
  membership events are publish-only for now.
