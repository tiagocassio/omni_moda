# Production runbook

## Roles, containers and accessories

- `config/deploy.yml` defines `web` (Puma/Thruster behind kamal-proxy, health path
  `/up`), `job` (`bin/jobs`, Solid Queue) and `consumer` (`bundle exec karafka server`).
  Only `web` runs the proxy; jobs and consumers are non-HTTP process roles supervised
  by Docker/Kamal restart policies (`unless-stopped`).
- Role-specific concurrency avoids conflicting variables: `WEB_CONCURRENCY` belongs to
  `web`; `JOB_CONCURRENCY` belongs to `job`. Both roles use the same production image
  with `BUNDLE_WITHOUT="development test"`.
- Accessories: `db` (`pgvector/pgvector:pg18`, init scripts create the
  `NOSUPERUSER NOBYPASSRLS` `omni_moda_app` role and install pgvector), `kafka`
  (single-node KRaft) and `wuzapi` (pin the image tag before rollout; `latest` is for
  local development only). Required `.kamal/secrets`: `RAILS_MASTER_KEY`,
  `POSTGRES_PASSWORD`, `OMNI_MODA_DATABASE_PASSWORD`, `WUZAPI_DB_PASSWORD`,
  `WUZAPI_ADMIN_TOKEN`, `WUZAPI_GLOBAL_ENCRYPTION_KEY`, `GEMINI_API_KEY` and the
  three `ACTIVE_RECORD_ENCRYPTION_*` keys. Never commit secrets or `.env*` other than
  `.env.example`.
- Local Compose mirrors the roles with healthchecks: `web` probes `/up`, `worker`
  checks the `bin/jobs` process, `consumer` checks the `karafka` process. `db`,
  `kafka` and `wuzapi` expose local-only default credentials; production values come
  from `.kamal/secrets`.
- Verify the deployment configuration with `bin/kamal config` before rolling out.

## Roles and RLS verification

- The Rails role is `omni_moda_app`, configured as `NOSUPERUSER NOBYPASSRLS` in every
  environment. Never run migrations or commands as `postgres` or a superuser.
- Verify the role and RLS posture automatically with:
  `bin/rails ops:verify_database` (also exposed in `bin/rails ops:status` and
  `GET /up/ops` as `database.role_safe`, `database.rls_enforced` and
  `database.schema_dump_no_comments`).
- Manual SQL check:
  `SELECT rolsuper, rolbypassrls FROM pg_roles WHERE rolname = current_user;`
  Both must be `false`.
- Verify the RLS policy stack:
  `SELECT relname, relrowsecurity, relforcerowsecurity FROM pg_class ...` for the
  tenant/branch tables. Any row with `rowsecurity = false` or `relforcerowsecurity = false`
  is an incident.
- Tenant queries must run inside `OmniModa::TenantContext.with`; branch-scoped paths
  set `app.current_scope = 'branch'` and comma-separated `app.current_branch_ids`.
  Missing context is fail-closed (zero rows), not an error to bypass.
- `pg_dump --no-comments` compatibility is verified by the same task: it checks that
  `structure_dump_flags` includes `--no-comments` (set in
  `config/initializers/schema_dump.rb` because commenting extension `vector` requires
  superuser ownership).

## Operational status, outbox and recurring checks

- Probes:
  - `GET /up` — liveness used by compose and kamal-proxy.
  - `GET /up/ops` — JSON aggregate status; returns `200` when every check passes and
    `503` when degraded. When `OPS_HEALTH_TOKEN` is set, send it as `X-Ops-Token` or
    `Authorization: Bearer <token>`. It exposes only counts, timestamps, booleans and
    job class names — never tenant IDs, user data, tokens, payloads or photos.
  - `bin/rails ops:status` — prints the same JSON for an operator shell.
  - `bin/rails ops:check` — same output and exits non-zero if any check is degraded.
- Checks reported:
  - Tenant `outbox_messages` (aggregated across tenants inside each tenant context) and
    global `platform_outbox_messages`: `pending`, `publishing`, `published`, `failed`,
    `failed_permanent`, `failed_retryable`, `stuck` (publishing older than
    `OPS_OUTBOX_STUCK_AFTER_SECONDS`, default 900s), oldest pending age and last
    published timestamp.
  - Kafka freshness from `kafka_processed_events`: total and recent processed events,
    last processed timestamp, consumer groups and whether the latest event is within
    `OPS_KAFKA_FRESHNESS_SECONDS` (default 3600s). Consumer lag additionally comes from
    `kafka-consumer-groups.sh` or Karafka Web UI; never delete idempotency rows to
    "fix" lag.
  - Recurring jobs from `config/recurring.yml` for the current environment:
    `PublishOutboxMessagesJob` (every minute), `Inventory::ExpireReservationsJob`
    (every minute) and `TryOn::PurgeExpiredJob` (every hour). Production also clears
    finished Solid Queue jobs hourly.
- Outbox recovery:
  1. Pending messages are published by the recurring `PublishOutboxMessagesJob` every
     minute, or manually with `bin/rails outbox:publish`.
  2. Stalled `publishing` rows older than `OUTBOX_STALE_PUBLISHING_AFTER_SECONDS`
     (default 900s) are reclaimed automatically by the publisher. Force an immediate
     sweep with `bin/rails outbox:publish` after verifying Kafka is reachable.
  3. Failed rows retry with backoff after `OUTBOX_FAILED_RETRY_AFTER_SECONDS` (default
     300s) up to `OUTBOX_MAX_PUBLISH_ATTEMPTS` (default 10). Permanent failures are not
     retried unless the operator explicitly runs:
     `OUTBOX_RETRY_FAILED_FORCE=true bin/rails outbox:retry_failed`
     Verify the payload before forcing a retry; permanent failures usually mean a bad
     envelope, an unmapped event type or a mismatched topic.
  4. A crash after `produce_sync` can duplicate; consumers dedupe by `event_id` through
     `kafka_processed_events`.
  5. Platform outbox uses `platform_events` / `platform_outbox_messages` and the same
     claim/retry semantics; `PublishOutboxMessagesJob` publishes both pipelines.

## Kafka consumer lag and topics

- Topics are canonical in `OmniModa::KafkaTopics`; reconcile them with
  `bin/kafka_create_topics`. Published-only topics must not gain placeholder consumers.
- Use the Karafka Web UI (development, `Karafka::Web.enable!` when `karafka-web` is
  installed) or `kafka-consumer-groups.sh --describe --group app` to inspect lag and
  committed offsets for the `omni_moda` client. Pair this with
  `/up/ops` `kafka.fresh` and `kafka.consumer_groups` for a quick freshness check.
- Restart the `consumer` service after changing `karafka.rb`, consumer classes or
  topics. Restart `worker` after adding job classes; both use the worker/consumer image
  built from the current `Gemfile.lock`.
- Poison envelopes are logged as `[Kafka] poison envelope skipped` and marked consumed;
  investigate the producer envelope before replaying data.

## Messaging webhooks (Instagram and WhatsApp)

- Instagram publishing uses the tenant's encrypted credentials and the Graph API
  (`INSTAGRAM_GRAPH_BASE_URL`). Publishing is asynchronous through
  `Social::PublishProductJob`; inspect `social_posts` and `/admin/social_posts` for
  status, and retry from the admin screen (`patch /admin/social_posts/:id/retry_publish`)
  or through the `Social::Commands::RetryPublish` command. Tokens are redacted from
  logs and errors; rotate the tenant token in the admin store settings if Meta reports
  expiry.
- Inbound webhooks are deliberately thin: verify and enqueue, then return success.
  - Instagram verification: `GET /webhooks/instagram` with the subscribe challenge;
    events arrive at `POST /webhooks/instagram`.
  - WuzAPI WhatsApp: `POST /webhooks/whatsapp/wuzapi/:store_slug` (per-store slug,
    tenant resolved from the slug).
  - Meta WhatsApp: `GET /webhooks/whatsapp/meta` and
    `GET|POST /webhooks/whatsapp/meta/:store_slug` with verify token validation.
- Webhooks enqueue `Messaging::ProcessIncomingMessageJob`, which dispatches
  `Messaging::Commands::ReceiveInboundMessage` and `Ai::Commands::RunAgentForMessage`.
  If a webhook returns `400` or `401`/`403`, check the verify token/secret and the store
  slug; if it returns `200` but the conversation is missing, inspect Solid Queue failed
  executions and `messaging.process_inbound` job logs. Malformed bodies are rejected
  before any database write. Never log authorization headers, tokens or raw message
  media.
- The inbox is `/admin/conversations`; handoff toggles via
  `patch /admin/conversations/:id/toggle_handoff` and replies dispatch commands through
  the command bus. Outbound delivery uses `Messaging::Commands::SendOutboundMessage`
  and records `message.sent` outbox events.

## AI agent fallback and handoff

- Set `AI_STUB=true` to force the deterministic local `Ai::ChatClient` stub; otherwise
  Gemini is used when `GEMINI_API_KEY` is present and the stub is used when it is not
  configured. Production agent failures must not block the conversation: inspect
  `/admin/agent_runs` (`AgentRun` records status, model, latency and redacted errors)
  and `AgentToolCall` rows for tool errors.
- `RunAgentForMessage` skips generation when the tenant has `ai_agent_enabled = false`.
  When `ai_handoff_on_low_confidence` is enabled, low-confidence or safety-fallback
  outcomes request human handoff through a conversation event and mark the conversation
  as handed off; operators reply manually from `/admin/conversations`.
- Unknown or malformed tool calls fail closed (no write), return a short fallback
  reply or handoff, and never expose system prompts or credentials. Check
  `conversation.opened`, `message.received`, `agent.run_completed` and
  `agent.handoff_triggered` outbox events when investigating routing.
- After changing `Gemini` model or credentials, restart `web` and `job`; verify a
  synthetic conversation in staging and confirm no API key appears in logs or
  `agent_runs.metadata`.

## Pix checkout and reconciliation

- Payment integrations and routes are global application configuration (no tenant
  scope, no RLS): `payment_integrations` stores the technical connection per provider
  (`stub`, `validapay`, `asaas`, `pagarme`) with environment/base URLs/timeouts in
  `settings` jsonb and secrets in encrypted `credentials`; `payment_routes` maps each
  `payment_method` (`pix`, `boleto`, `card`, `all`) to one or more integrations with
  `priority` and `enabled`. Configure them internally with
  `CommandBus.dispatch(Payments::Commands::SaveIntegration, ...)` and
  `Payments::Commands::SaveRoute`, which validate provider capabilities, encrypt
  credentials and emit secret-free platform events
  `payment.integration_updated` / `payment.route_updated` on the `platform-event`
  topic. Receiving Pix and bank data live per branch in encrypted
  `branches.payment_settings` (`pix_key_type`, `pix_key`, `bank`), never in tenant
  columns and never in HTML forms exposed to store tenants.
- Provider registry: `Payments::Providers::Registry` declares capabilities (`stub`
  Pix/Boleto/Card, `validapay` Pix, `asaas` Pix/Boleto, `pagarme` Pix/Boleto/Card) and
  builds the adapter for an integration. ValidaPay and stub are implemented; Asaas and
  Pagar.me adapter slots fail fast with `ConfigurationError` until their API contracts
  are implemented, so the router can skip them during failover without faking charges.
  `PIX_PROVIDER`/`VALIDAPAY_*` ENV values remain development/bootstrap fallbacks when no
  route/integration overrides them; production never silently uses the stub when a
  route exists or when a remote provider fails.
- ValidaPay contract (check `https://docs.validapay.com.br/` for updates):
  OAuth2 client credentials `POST /auth/token` (`grant_type=client_credentials`,
  `client_id`, `client_secret`, `scope=charges/write`); access tokens are cached per
  integration/client in `Rails.cache` with an expiry buffer. Production API base is
  `https://api.validapay.com.br` and auth base `https://oauth2.validapay.com.br`;
  sandbox uses `https://sandbox.validapay.com.br` and
  `https://oauth2-sandbox.validapay.com.br`. Override with the integration `settings`
  (`base_url`, `auth_url`, `open_timeout_seconds`, `read_timeout_seconds`) or
  `VALIDAPAY_BASE_URL`/`VALIDAPAY_AUTH_URL` when using the ENV fallback.
- `Payments::Providers::ValidapayProvider` sends `POST /v1/charges/pix` with amount in
  reais, `paymentMethod=pix`, `externalTxid` (order code), order metadata
  (`tenant_id`, `branch_id`, `order_id`, `order_code`, `external_reference`) and
  customer data mapped to `customer.documentNumber`, `customer.name`, `customer.cep`,
  `customer.phone`, `customer.email`. `expiration`/COBV is sent only when the full
  `documentNumber` + `name` + `cep` trio is present because ValidaPay rejects partial
  COBV customer data. The provider extracts `emv` (also `copy_and_paste` for older
  payloads) as `qr_code_payload`, `qrCode`/`qr_code_url`, the charge id as `transaction_id` and
  metadata `external_reference`. The adapter receives the global integration plus the
  branch receiving settings for reconciliation. In production a ValidaPay
  configuration/HTTP/timeout problem raises `Payments::PixProvider::ConfigurationError`
  or `ApiError`; it never silently falls back to the stub.
- Routing, failover and circuit breaker: `Payments::Router` resolves active global
  routes for the payment method (specific routes first, then `all` routes, ordered by
  `priority` and skipping disabled routes/inactive integrations).
  `Payments::ChargeProcessor` tries each provider in order, records one
  `payment_attempts` row per attempt (tenant/branch scoped with RLS) with `provider`,
  `status`, `error_code`, `duration_milliseconds`, `external_reference` and `transaction_id`, and links the
  winning attempt to the `pix_payments` row (`payment_attempts.pix_payment_id` /
  `pix_payments.winning_attempt`). Availability failures (network errors, 401/403,
  408, 429, 5xx, missing configuration) fail over to the next route; payload
  validation/business 4xx errors do not. Ambiguous read timeouts/resets mark the
  attempt `unknown`, stop failover (avoiding a duplicate charge), and
  `CreateOrderWithPix` enqueues `Payments::ReconcileAttemptJob` after commit.
  `Payments::CircuitBreaker` is keyed by `payment_integration_id` in `Rails.cache`,
  opens after `PAYMENT_CIRCUIT_FAILURE_THRESHOLD` (default 3) consecutive availability
  failures for `PAYMENT_CIRCUIT_COOLDOWN_SECONDS` (default 60) and skips the provider
  while open; a successful probe closes it. Do not retry manually while an attempt is
  `unknown`; reconcile it first.
- Webhook URL: `POST /webhooks/payments/:provider/:store_slug` (for example
  `.../validapay/:store_slug` or `.../stub/:store_slug`; provider must exist in the
  registry and have a global `payment_integrations` row). Register the ValidaPay URL
  in ValidaPay at Integração → Webhooks for at least `payment.success` (plus
  `charge.created`, `refund.*` and expiration events if desired). ValidaPay sends
  `X-Webhook-Signature: t=<timestamp>,v1=<hmac>` where
  `v1 = HMAC_SHA256(secret, "<t>.<raw_body>")`; the controller verifies it with
  `ActiveSupport::SecurityUtils.secure_compare` and a 5-minute timestamp window using
  the integration credential `webhook_secret` (or `VALIDAPAY_WEBHOOK_SECRET`). The raw
  body is read before parsing params. Invalid signatures return `403`, unknown
  providers/integrations/payments return `404`, unsupported events
  (`refund.confirmed`, expirations, etc.) return `200 OK` without enqueueing, and
  `X-Webhook-Id` retries are deduplicated for 24h per provider/tenant.
  `payment.success` resolves the payment by metadata `external_reference`, `chargeId`
  or metadata `order_id`, returns `200` without enqueueing when already paid, and
  otherwise enqueues `Checkout::ConfirmPixPaymentJob` (no HTTP or DB mutation in the
  controller). Events from a provider that did not win the charge are ignored because
  the payment lookup is scoped by provider.
- Local order → charge idempotency lock (because ValidaPay's `POST /v1/charges/pix`
  is not idempotent and `externalTxid` is not an idempotency key): storefront checkout
  forms carry a per-form hidden `checkout_token` passed as the command
  `idempotency_key`; reservation retries fall back to `reservation:<id>` and AI tool
  checkouts use `ai-checkout:<agent_run-or-message-id>:<variant-id>:<quantity>`.
  `orders.idempotency_key` has a unique partial index per tenant, so a repeated or
  concurrent submission returns the existing order/Pix payment without calling
  ValidaPay again; a second pending Pix payment for the same order is rejected by both
  a model validation and the partial unique index
  `index_pix_payments_one_pending_per_order`. If a provider call times out after an
  ambiguous response and the whole transaction rolls back, the local order is gone;
  reconcile any orphan charge by `metadata.external_reference`/`order_id` in the
  ValidaPay panel before retrying manually.
- Sandbox simulation: authenticate with sandbox credentials, create a charge with
  `POST /v1/charges/pix` and settle it in ValidaPay sandbox with
  `POST /v1/wallet/pay/:chargeId` (`wallet/write` scope), which triggers a
  `payment.success` webhook. Never use production credentials against sandbox.
- Order flow: storefront reservation (`Inventory::Commands::ReserveStock`) ->
  checkout (`Checkout::Commands::CreateOrderWithPix`) -> `ChargeProcessor` attempts +
  winning `pix_payments` row -> webhook `POST /webhooks/payments/:provider/:store_slug`
  -> `Checkout::ConfirmPixPaymentJob` -> `Checkout::Commands::ConfirmPixPayment`.
  Confirmation is idempotent and requires both payment and order to reach paid state;
  duplicate webhooks are safe. Stub/legacy provider webhooks authenticate with the
  `stub` integration `webhook_secret` through `X-Webhook-Token`/`X-Pix-Token`/bearer
  token or `X-Pix-Signature` HMAC-SHA256 of the raw body; configure a secret in
  production (requests without it are rejected unless Rails.env.local?).
- ValidaPay secret rotation: in ValidaPay Integração → API create a new credential
  pair, update the global `validapay` integration via
  `Payments::Commands::SaveIntegration` (the cached OAuth token is invalidated on the
  next auth retry or after its expiry buffer; token cache key includes integration id,
  client id and base URLs), test one sandbox/charge, then remove the old credential in
  ValidaPay. For the webhook secret, create/rotate the webhook secret in ValidaPay,
  update the integration `webhook_secret` immediately, and confirm delivery with a
  sandbox event; keep secrets only in `.kamal/secrets` or the encrypted credentials
  JSON, never in logs or tickets.
- Reservations expire through `Inventory::ExpireReservationsJob` every minute
  (`RESERVATION_TTL_MINUTES`, default 15) and release reserved variant stock.
- Reconciliation steps:
  1. Inspect `GET /admin/orders` and `GET /admin/reservations`; open an order to compare
     `pix_payments` status, `provider`, `transaction_id`, `external_reference` and reservation
     expiry. Inspect `payment_attempts` for that order (inside the tenant context) to
     see failed fallback providers and any `unknown` attempt before taking action.
  2. For missing webhooks, locate the provider transaction by `chargeId`/`txid` or
     `external_reference` in the provider panel or `GET /v1/charges/:chargeId/status`
     and reconcile before changing anything. `Payments::ReconcileAttemptJob` leaves an
     attempt `unknown` when its adapter has no reconciliation lookup; do not create a
     second charge manually until the provider confirms the first was not created.
     Never paste API keys, client secrets or tokens into tickets or logs.
  3. Operator confirmation/cancellation must go through the admin actions
     `patch /admin/orders/:id/confirm_payment` and `patch /admin/orders/:id/cancel`
     (Command Bus), not direct SQL. Cancelling releases stock and emits
     `order.cancelled`; confirmation emits `order.paid`.
  4. If a job is stuck in Solid Queue, retry the failed execution after confirming the
     webhook body is well formed. Keep integration webhook secrets distinct from
     provider API keys and rotate compromised values immediately.
  5. `GET /up/ops` reports the `payments` block (circuits per integration, attempt
     totals by status/provider, failover count, stale unknown attempts and last
     failure timestamp) without credentials or PII. An open circuit or an `unknown`
     attempt older than `OPS_UNKNOWN_ATTEMPT_STALE_SECONDS` (default 900) makes the
     payments check fail and `/up/ops` return `503`; clear the underlying provider or
     reconciliation issue, then confirm the probe recovers.

## LGPD virtual try-on consent and photo purge

- Consent is required before any try-on job: `TryOn::Commands::RequestTryOn` fails
  closed without an active, non-expired `try_on_consents` record for the branch,
  channel and external user. Consent versions default to `TRY_ON_CONSENT_VERSION`
  (default `1.0`) and expire after `TRY_ON_CONSENT_DAYS` (default 365).
  `GrantConsent`/`RevokeConsent` also sync `conversations.opt_in_try_on_at` and emit
  `try_on.consent_granted` / `try_on.consent_revoked`.
- Storefront customers opt in and upload photos at `/s/:store_slug`; only hashes of IP
  and user-agent are stored, never raw values. Raw source/result images are Active
  Storage attachments on `try_on_jobs` (`source_photo`, `result_photo`) and must never
  be logged or included in support tickets.
- Provider: `TRY_ON_PROVIDER=gemini_image` and `GEMINI_API_KEY` in production;
  `TRY_ON_STUB=true` explicitly forces the deterministic stub (never use it in
  production). Production defaults to the remote provider and refuses to stub
  implicitly; secrets are redacted from provider errors and `inspect`.
- Retention and purge:
  - `TRY_ON_RETENTION_HOURS` (default 24) sets each job's `expires_at` when requested.
  - `TryOn::PurgeExpiredJob` runs hourly from `config/recurring.yml` and dispatches
    `TryOn::Commands::PurgeExpiredTryOns`, which marks expired or revoked jobs
    `expired`/`deleted`, removes both Active Storage attachments and emits
    `try_on.purged`.
  - Customers can revoke immediately from the result page (same command path); the
    admin `/admin/try_on_jobs` screen shows consent state and supports revoke/purge
    actions. If storage deletion fails, retry the purge from the admin screen or run
    `TryOn::PurgeExpiredJob.perform_now` in a console inside the tenant context.
  - Verify no retained binaries remain for deleted jobs:
    `SELECT count(*) FROM active_storage_attachments aa JOIN try_on_jobs j ON j.id = aa.record_id WHERE aa.record_type = 'TryOnJob' AND j.deleted_at IS NOT NULL;`
    must be zero. Check the storage volume backup retention matches the LGPD purge
    policy; backups older than the retention window are not automatically scrubbed.

## Database backup and restore

- `db/structure.sql` is dumped with `pg_dump --no-comments` through
  `config/initializers/schema_dump.rb`; the comment on extension `vector` requires
  superuser ownership and is intentionally omitted. Run `bin/rails ops:verify_database`
  after schema or image changes.
- Take logical backups with the owning role or a dedicated backup role; verify restore
  into a non-superuser database preserves the RLS policies and pgvector extension.
- After a restore, verify the `next_domain_event_version` function exists and is
  `SECURITY DEFINER`:
  `SELECT proname, prosecdef FROM pg_proc WHERE proname = 'next_domain_event_version';`

## CI and pre-commit gates

- `.github/workflows/ci.yml` runs Brakeman, bundler-audit, RuboCop, controller/architecture
  gates, asset builds (`npm run build`, `npm run build:css`), `npm audit --audit-level=high`
  and full RSpec against `pgvector/pgvector:pg18` with the non-superuser role.
- `config/ci.rb` (`bin/ci`) runs setup, asset builds, `bin/ci_controller_writes`,
  `bin/ci_architecture_audit`, `bundle exec rspec`, `bin/rubocop`, `bin/bundler-audit`,
  `npm audit --audit-level=high` and Brakeman. Run it before promoting a hotfix; never
  commit `.env`, keys, tokens or `config/master.key`.
- Never log access tokens, passwords or secrets; redact them from client errors and
  Kafka envelope payloads.

## Go-live smoke verification

Run against the Compose stack after `docker compose up -d` or a release environment:

1. `curl -fsS http://localhost:<port>/` and `/s/demo` return `200`; `/up` returns `200`;
   `/up/ops` returns JSON with `status: "ok"`.
2. Sign in at `/login` with a seeded/admin account and open `/admin/products`,
   `/admin/conversations`, `/admin/agent_runs`, `/admin/orders`, `/admin/reservations`
   and `/admin/try_on_jobs`.
3. Exercise one synthetic flow: inbound webhook -> `ProcessIncomingMessageJob` ->
   reservation -> Pix checkout -> payment webhook confirmation -> try-on consent,
   upload, processing and purge/revoke. Verify the resulting outbox events and admin
   pages, then clean up synthetic smoke records (and Active Storage blobs) so no test
   PII remains.
4. Run `bin/rails ops:status` and `bin/rails ops:verify_database`; confirm failures are
   investigated before rollout.
