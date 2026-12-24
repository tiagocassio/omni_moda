# Production runbook

## Roles and RLS verification

- The Rails role is `omni_moda_app`, configured as `NOSUPERUSER NOBYPASSRLS` in every
  environment. Never run migrations or commands as `postgres` or a superuser.
- Verify the role:
  `SELECT rolsuper, rolbypassrls FROM pg_roles WHERE rolname = current_user;`
  Both must be `false`.
- Verify the RLS policy stack:
  `SELECT relname, relrowsecurity, relforcerowsecurity FROM pg_class ...` for the
  tenant/branch tables. Any row with `rowsecurity = false` or `relforcerowsecurity = false`
  is an incident.
- Tenant queries must run inside `OmniModa::TenantContext.with`; branch-scoped paths
  set `app.current_scope = 'branch'` and comma-separated `app.current_branch_ids`.
  Missing context is fail-closed (zero rows), not an error to bypass.

## Outbox recovery (tenant + platform)

1. Inspect tenant outbox counts by status and age, inside each tenant context when
   using Rails. Platform outbox is global and needs no tenant context.
2. Pending messages are published by the recurring `PublishOutboxMessagesJob` every
   minute, or manually with `bin/rails outbox:publish`.
3. Stalled `publishing` rows older than `OUTBOX_STALE_PUBLISHING_AFTER_SECONDS`
   (default 900s) are reclaimed automatically by the publisher. To force an immediate
   sweep, run `bin/rails outbox:publish` after verifying Kafka is reachable.
4. Failed rows retry with backoff after `OUTBOX_FAILED_RETRY_AFTER_SECONDS` (default
   300s) up to `OUTBOX_MAX_PUBLISH_ATTEMPTS` (default 10). Permanent failures are not
   retried unless the operator explicitly runs:
   `OUTBOX_RETRY_FAILED_FORCE=true bin/rails outbox:retry_failed`
   Verify the payload before forcing a retry; permanent failures usually mean a bad
   envelope, an unmapped event type or a mismatched topic.
5. A crash after `produce_sync` can duplicate; consumers dedupe by `event_id` through
   `kafka_processed_events`. Never delete consumer idempotency rows to "fix" lag.
6. Platform outbox uses `platform_events` / `platform_outbox_messages` and the same
   claim/retry semantics; `PublishOutboxMessagesJob` publishes both pipelines.

## Kafka consumer lag and topics

- Topics are canonical in `OmniModa::KafkaTopics`; reconcile them with
  `bin/kafka_create_topics`. Published-only topics must not gain placeholder consumers.
- Use the Karafka Web UI (development, `Karafka::Web.enable!` when `karafka-web` is
  installed) or `kafka-consumer-groups.sh --describe --group app` to inspect lag and
  committed offsets for the `omni_moda` client.
- Restart the `consumer` service after changing `karafka.rb`, consumer classes or
  topics. Restart `worker` after adding job classes; both use the worker/consumer image
  built from the current `Gemfile.lock`.
- Poison envelopes are logged as `[Kafka] poison envelope skipped` and marked consumed;
  investigate the producer envelope before replaying data.

## Database backup and restore

- `db/structure.sql` is dumped with `pg_dump --no-comments` through
  `config/initializers/schema_dump.rb`; the comment on extension `vector` requires
  superuser ownership and is intentionally omitted.
- Take logical backups with the owning role or a dedicated backup role; verify restore
  into a non-superuser database preserves the RLS policies and pgvector extension.
- After a restore, verify the `next_domain_event_version` function exists and is
  `SECURITY DEFINER`:
  `SELECT proname, prosecdef FROM pg_proc WHERE proname = 'next_domain_event_version';`

## Incident checks

- `bin/ci_architecture_audit` fails on controller writes, commands without domain
  events and unmapped event types.
- `bin/ci_controller_writes` enforces the controller write gate.
- Run the full RSpec suite, RuboCop, Brakeman, bundler-audit and npm audit before
  promoting a hotfix; never commit `.env`, keys, tokens or `config/master.key`.
- Never log access tokens, passwords or secrets; redact them from client errors and
  Kafka envelope payloads.
