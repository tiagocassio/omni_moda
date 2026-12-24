# OmniModa

Multi-tenant SaaS for Brazilian clothing stores: catalog and inventory management,
automatic publishing to Instagram, unified customer conversations across Instagram
and WhatsApp, an AI sales agent backed by live SQL stock, reservations that prevent
cross-channel overselling, a Highlight-styled link-in-bio storefront and an optional
AI virtual try-on.

This repository currently contains the EPIC-01 foundation: multi-tenancy with
PostgreSQL Row-Level Security, authentication and authorization, the DaisyUI/Tailwind
base layout, the Docker Compose development stack and the Kamal production config.

## Stack

- Ruby 4.0.10, Rails 8.1 (Hotwire/Turbo + JSON endpoints for webhooks)
- PostgreSQL 18 with `pgvector` and Row-Level Security (RLS) on tenant tables
- Apache Kafka 4 (KRaft mode) + Karafka for CQRS domain events via transactional outbox
- Solid Queue, Solid Cache and Solid Cable (no Redis)
- Tailwind CSS 4 + DaisyUI 5 + Stimulus (npm, esbuild, `@tailwindcss/cli`)
- ViewComponent 4 + Lookbook 2.3 for the design system (Storybook-style previews)
- Pundit policies, Active Record Encryption for provider credentials
- RSpec, FactoryBot, WebMock, Shoulda Matchers
- Docker Compose for development, Kamal 2 for production

## Requirements

- Docker with Compose v2
- Ruby 4.0.10 and Node 24 (only for host-side commands; everything can run inside
  the Compose containers)

## Local development (Docker Compose)

```bash
cp .env.example .env
docker compose up -d db kafka
docker compose run --rm web bin/rails db:prepare
bin/kafka_create_topics
docker compose up -d
```

- Store panel (tenant subdomain): http://demo.localhost:3001/login
- Public link-in-bio storefront: http://localhost:3001/s/demo
- Platform landing page: http://localhost:3001
- Design system (Lookbook): http://localhost:3001/lookbook
- WuzAPI admin: http://localhost:8081 (internal token in `WUZAPI_ADMIN_TOKEN`)
- PostgreSQL: `127.0.0.1:55432` (user `omni_moda_app`, password `omni_moda_app`)
- Kafka (KRaft): `127.0.0.1:29093` (internal listener `kafka:9092`); `consumer`
  service runs Karafka consumers.

The `web` container runs `db:prepare` on boot, creating the primary database, the
Solid Queue/Cache/Cable databases and the seed data. Seeds create the tenant `demo`
and the owner `owner@omnimoda.test` with password `password123`.

Ports 55432 (Postgres), 3001 (web), 8081 (WuzAPI) and 29093 (Kafka) are used by
default to avoid clashing with other local stacks; override `DB_HOST_PORT`,
`WEB_PORT`, `WUZAPI_HOST_PORT` and `KAFKA_HOST_PORT` in `.env` if needed.

Asset builds (`npm run build` and `npm run build:css`) are not watched by the
`web` container. For front-end work run the watchers on the host (`bin/dev` uses
`foreman` with `Procfile.dev`), or rebuild once with `npm run build && npm run build:css`.

### Running commands and tests

```bash
docker compose exec web bin/rails console
docker compose exec web bin/rails db:migrate
docker compose exec web bundle exec rspec
```

The suite always forces `RAILS_ENV=test`; test specs do not need extra flags.

## Multi-tenancy and Row-Level Security

- Tenants are resolved from the request subdomain (`demo.localhost` in development,
  `demo.omnimoda.com.br` in production). Set `TLD_LENGTH` to match the base domain:
  `0` for `localhost`, `1` for `example.com`, `2` for `example.com.br`.
- The RLS stack lives in `lib/omni_moda/`: `OmniModa::TenantScope` (tenant id scope
  object), `OmniModa::TenantContext` (block-scoped context),
  `OmniModa::TenantScopeConnection` (session `SET`/`SET LOCAL` plus
  `RESET` and raw-connection fingerprint), `OmniModa::TenantRls` (read/write scope
  helpers and `write_transaction`) and `OmniModa::TenantRlsPolicies` (central policy
  generator with `ensure!`, `enable!`, `disable!` and `tenant_table_policies_for`).
- Every business table (`memberships`, `products`, `product_variants`,
  `social_posts`, `domain_events`, `outbox_messages` and future tenant tables) gets
  `tenant_id`, a foreign key, `ENABLE` and `FORCE ROW LEVEL SECURITY`, and the
  `tenant_isolation` policy:
  `USING` and `WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::uuid)`.
  Only `tenants` and `users` are global without RLS; `kafka_processed_events` is
  global consumer idempotency storage. New tenant-table migrations call
  `OmniModa::TenantRlsPolicies.enable!(table)` in `up` (or add a refresh migration
  calling `ensure!`); `20261225000001_refresh_tenant_rls_policies` centralizes the
  existing tables.
- `TenantScopeMiddleware` resolves the store from the subdomain before the controller
  and wraps the request in `OmniModa::TenantContext.with(tenant)`.
  `ApplicationController` includes `TenantRlsRequestScope`, which re-applies the read
  scope at the start of each action; unknown store subdomains render 404. The public
  storefront on the root domain opens its own context. Background jobs, webhooks and
  seeds open their own `OmniModa::TenantContext.with(tenant)`.
- `OmniModa::TenantContext.with(tenant)` (alias `.with_tenant`, also exposed as
  `ApplicationRecord.with_tenant`) sets `Current.tenant` and applies the session-level
  `app.current_tenant_id` setting through `OmniModa::TenantScopeConnection.apply!`; it
  restores the previous scope or clears the setting when the block exits. Outside a
  context, RLS tables return no rows and reject writes (fail closed).
- `config/initializers/tenant_rls_transaction.rb` prepends
  `ActiveRecord::Base.transaction` so every transaction opened with an active tenant
  context also applies `SET LOCAL app.current_tenant_id` (`skip_tenant_rls: true` opts
  out). `ApplicationCommand#write_transaction` uses
  `OmniModa::TenantRls.write_transaction` and falls back to a plain transaction when no
  tenant is current.
- The Rails database role (`omni_moda_app`) is **not** a superuser and has
  `NOBYPASSRLS`, so RLS is enforced in development, tests and production. The role is
  created by `docker/postgres/init/01-roles.sh` (or the Kamal db accessory files).
- The Rails query cache is not tenant-aware; avoid switching tenants inside a single
  request, and note that specs disable it per example.

### Database structure

`config.active_record.schema_format` is `:sql` because RLS policies and pgvector
columns do not round-trip through `schema.rb`. `db/structure.sql` is the source for
test database loads. `pg_dump` is run with `--no-comments` (see
`config/initializers/schema_dump.rb`) so that the non-superuser role can load the
dump (`COMMENT ON EXTENSION vector` requires owning the extension). The extension is
installed in `template1` by `docker/postgres/init/02-extensions.sql`.

The Solid Queue/Cache/Cable schemas are kept as regular migrations under
`db/queue_migrate`, `db/cache_migrate` and `db/cable_migrate`, with `schema_dump: false`
for those databases. `db:prepare` migrates all four databases.

## Authentication and authorization

- `User` uses `has_secure_password`; `users.admin` marks a **platform-wide OmniModa
  super admin** (not a tenant role). Tenant roles are `owner` and `staff` in
  `memberships.role`.
- Sessions are cookie-based and scoped to the tenant subdomain. Signing in requires a
  membership in the current store unless the user is a platform super admin.
- Pundit policies: `ApplicationPolicy` (default deny), `TenantPolicy`,
  `MembershipPolicy`. `TenantPolicy#show?` allows any member; `update?`/`destroy?`
  require `owner` or super admin. `MembershipPolicy` is owner/super-admin only.
- `users` and `tenants` are global tables without RLS; every other business table
  must include `tenant_id` with an RLS policy.

## Application architecture: CQRS, Command Bus and CTE queries

Writes go through commands and the `CommandBus`; complex reads and read models
go through queries and the `QueryBus`. Operational tables remain the source of
truth (no Event Sourcing replay).

- Base classes: `app/services/command_bus.rb`, `app/services/query_bus.rb`,
  `app/commands/application_command.rb`, `app/queries/application_query.rb`.
- Domain commands live in `lib/<context>/commands/<verb>_<noun>.rb` and inherit
  `ApplicationCommand` (`write_transaction` opens a transaction and applies the tenant
  RLS write scope; without a current tenant it falls back to a plain transaction and
  RLS fails closed). Controllers dispatch them with
  `CommandBus.dispatch(CommandClass, **kwargs)` and never call `create!`,
  `update!` or `destroy!` for domain mutations; `bin/ci_controller_writes` enforces
  this in CI.
- Commands return `Result = Data.define(...)` value objects for expected outcomes
  (`success: false` plus Active Record errors for form validations) and raise
  typed errors from `lib/<context>/errors.rb` for invalid transitions.
- Read models live in `app/queries/` and are called with `QueryBus.ask`. They use
  PostgreSQL CTE queries (`WITH ...`) with named binds and prebuilt SQL fragments
  only through `ApplicationQuery.sanitize_with_fragments`, returning `Data.define`
  DTOs. They must run inside `OmniModa::TenantContext.with` so RLS stays enforced.
- Current implementations: `Catalog::Commands::CreateProduct`, `UpdateProduct`,
  `DestroyProduct`, `AdjustVariantStock`, `GenerateProductEmbedding`;
  `Social::Commands::CreatePost`, `PinHighlight`, `RetryPublish`,
  `PublishProduct`, `MarkPostFailed`; `StorefrontCatalog` and
  `AdminProductCatalog`.

## Apache Kafka eventing and transactional outbox

Kafka (KRaft mode) carries CQRS **domain events**; Solid Queue keeps background jobs
(image processing, embeddings, Instagram polling and outbox publishing).

- Local stack: `compose.yaml` runs `apache/kafka:4.3.1` on host port `29093`
  (container `29092`, internal listener `kafka:9092`) plus a `consumer` service
  running `bundle exec karafka server`. Create topics with `bin/kafka_create_topics`.
- Contract: `lib/omni_moda/kafka_topics.rb` (hyphen-separated topic names, the same
  string as `event_type`) and `lib/omni_moda/event_envelope.rb` (`event_id`,
  `tenant_id`, `aggregate_type`, `aggregate_id`, `event_type`, `payload`,
  `occurred_at`).
- Outbox: commands dispatch `RecordDomainEvent` inside `write_transaction`, which
  appends an immutable `DomainEvent` with a per-aggregate version and creates an
  `OutboxMessage`. `OutboxPublisher` sweeps tenants under RLS, claims with
  `FOR UPDATE SKIP LOCKED` and produces synchronously with Karafka, tracking
  `publishing_claimed_at`/`kafka_sent_at`, stale reclaim, retries and permanent
  failures. `PublishOutboxMessagesJob` runs every minute from
  `config/recurring.yml`; `rake outbox:publish` and `rake outbox:retry_failed` are
  also available.
- Consumers: `ApplicationConsumer` parses the envelope, opens
  `OmniModa::TenantContext` for `tenant_id`, takes an advisory lock and records
  `KafkaProcessedEvent` (unique on `event_id`, `topic`, `consumer_group`) in the
  handler transaction. `DomainOutboxConsumer` and `DomainEventConsumer` are routed
  in `karafka.rb`.
- Published events: `product-created`, `product-updated`, `product-destroyed`,
  `product-variant-stock-adjusted`, `product-embedding-generated`,
  `social-post-created`, `social-post-retry-requested`, `social-highlight-pinned`,
  `social-post-published` and `social-post-failed`.

## Design system: ViewComponent, DaisyUI and Lookbook

- Reusable components live in `app/components/ui/` (`Ui::ButtonComponent`,
  `Ui::BadgeComponent`, `Ui::AlertComponent`, `Ui::CardComponent`, shared
  `Ui::HtmlOptions`) and use DaisyUI 5 classes. Views render these components
  instead of duplicating markup.
- `view_component` previews live in `spec/components/previews/ui/` and render with
  the `lookbook_preview` layout. Lookbook 2.3 (the Storybook-style browser used by
  the reference setup) is mounted at `/lookbook` in development only.
- Component specs live in `spec/components/ui/` (`type: :component`, `render_inline`).
  Tailwind scans `app/components` and the previews so DaisyUI classes stay in the
  compiled CSS.
- New components, previews and specs must be created with
  `bin/rails generate view_component:component ... --preview --preview-path spec/components/previews`.

## Catalog, embeddings and storefront

- `products` and `product_variants` carry `tenant_id` and the same `tenant_isolation`
  RLS policy as memberships. `products.embedding` is a `vector(768)` column
  (`EMBEDDING_DIMENSIONS`, read when the migration runs) indexed with HNSW
  (`vector_cosine_ops`) for semantic search.
- `ProductVariant` enforces `stock_reserved <= stock_total` both in Ruby and with a
  PostgreSQL CHECK constraint; `available_stock` is always `stock_total -
  stock_reserved`. `price` accepts `129,90` / `129.90` and writes `price_cents`.
- Product photos use Active Storage (`has_many_attached :photos`), restricted to
  JPEG/PNG/WebP up to 5 MB. Active Storage tables are global (polymorphic, no RLS).
- `Ai::EmbeddingService` is provider-agnostic: Gemini (`:embedContent`) when
  `GEMINI_API_KEY` is present, otherwise a deterministic local stub. The dimension is
  configurable via `EMBEDDING_DIMENSIONS`.
- `Catalog::GenerateProductEmbeddingJob` runs on Solid Queue, opens
  `OmniModa::TenantContext.with`, rebuilds the payload from name, description, category
  and tags, and stores the vector. The callback enqueues it when any of those fields
  changes.
- Admin catalog (subdomain, owner/staff or platform super admin, Pundit policies
  `ProductPolicy` / `ProductVariantPolicy`): `/admin/products` with filters (category,
  active status, search by name/category/SKU), product form with nested variants
  (Stimulus `nested-form`) and photo uploads, and inline stock adjustment with Turbo
  Frames on the product page.
- Public storefront: `/s/:store_slug` on the root domain, no login. Renders only
  active products of that tenant inside `OmniModa::TenantContext.with`. Instagram
  Highlights-style circular category tabs filter the grid with Stimulus
  (`category-filter`); the product drawer (`product-drawer`) selects a variant and
  keeps price, stock badge, SKU and CTAs in sync. WhatsApp CTA uses
  `https://wa.me/<whatsapp_phone>?text=...` with the SKU and product name; Instagram
  CTA uses `https://ig.me/m/<instagram_handle>`, plus a copy-SKU button. Storefront
  fields live on `tenants`: `whatsapp_phone`, `instagram_handle`, `bio`.

## Instagram publishing and highlights

- Each store configures its own Instagram professional account credentials in
  `tenants`: `instagram_user_id` and the encrypted `instagram_access_token` (Active Record
  Encryption). When they are missing in development/test, or when
  `INSTAGRAM_STUB=true`, `Social::InstagramClient` runs in stub mode so the whole
  publishing flow can be exercised without a Meta app. `INSTAGRAM_STUB=false` forces
  the real API (and fails clearly if credentials are missing); production never
  falls back to the stub.
- `Social::InstagramClient` talks to the Graph API Content Publishing endpoints
  (`/{ig-user-id}/media`, `/{container-id}?fields=status_code`,
  `/{ig-user-id}/media_publish`, `/{media-id}?fields=permalink`). The base URL comes
  from `INSTAGRAM_GRAPH_BASE_URL` (default `https://graph.facebook.com/v23.0`). The
  token is sent in the `Authorization: Bearer` header and redacted from error
  messages and from `inspect`; failures raise typed errors (`ApiError`,
  `RateLimitError`, `AuthenticationError`, `NetworkError`,
  `MissingCredentialsError`).
- `Social::PublishProductJob` (Solid Queue, inside `OmniModa::TenantContext.with`) builds
  the caption from the product when the post caption is blank (name, price range,
  available sizes, `/s/:store_slug` link), creates the media container (`IMAGE`,
  `CAROUSEL` with child containers per photo, `REELS`, `STORIES`), polls
  `status_code` by re-enqueueing itself every 10 seconds (max 10 attempts, never
  sleeping inside the worker), publishes the container and stores `instagram_media_id`,
  `permalink`, `status: published` and `published_at`. Rate limits and network errors
  retry with polynomial backoff; exhausted retries and API errors mark the post
  `failed` with a sanitized `error_message`.
- `social_posts` has `tenant_id` with the same `tenant_isolation` RLS policy, check
  constraints for `media_type`/`status` and a partial unique index on
  `(tenant_id, instagram_media_id)`. `photo_attachment_ids` stores the selected Active
  Storage attachments (empty means all product photos); `video_url` feeds Reels and
  video Stories.
- Admin UI: the product page has a **Publicar no Instagram** modal (format, editable
  caption pre-filled from the product, photo selection, optional video URL).
  `/admin/social_posts` lists posts with status badges, permalink and a retry button
  for failed posts, plus the **Destaques pendentes (Stories)** card. Because the API
  cannot pin Highlights, a published Story appears there with *"Story publicado!
  Toque para fixar no Destaque [Categoria]"* and a **Fixar no Destaque** button that
  sets `highlight_pinned_at` via Turbo Stream.
- Public URLs used in captions and media containers come from `STOREFRONT_BASE_URL`
  (or `APP_BASE_URL`), which is required in production. Instagram must be able to
  download the media URLs, so in production point `MEDIA_BASE_URL` at a public HTTPS
  host (or serve Active Storage from S3/CloudFront).

## Coding standards and gates

- **Generators first:** any project file a Rails generator supports (models,
  migrations, jobs, controllers, scaffolds, specs, ViewComponent components and
  previews) must be created with `bin/rails generate`, never written by hand or a
  custom script. Edit the generated files afterwards.
- All code, identifiers, migrations, routes, tests, commits and internal docs are in
  English; all UI copy and validation messages are in Portuguese through I18n only
  (`config/locales/pt-BR.yml` and `config/locales/models/*_pt-BR.yml`), never
  hardcoded in views, controllers, helpers, models or components.
- **Schema and identifier naming:** never name database columns after external tools
  or providers (`wuzapi_*`, `validapay_*`, `asaas_*`); use generic channel/domain
  columns (`whatsapp_base_url`, `whatsapp_access_token`) or JSONB
  `settings`/encrypted `credentials` for provider-specific data, keeping adapter
  names in code and data rows. Never abbreviate words in Ruby/JS identifiers,
  database columns, routes, JSON keys or tests (`txid` -> `transaction_id`,
  `ig_media_id` -> `instagram_media_id`, `latency_ms` -> `latency_milliseconds`,
  `external_customer_ref` -> `external_customer_reference`, `opt_in_tryon_at` ->
  `opt_in_try_on_at`); standard acronyms and domain terms (`id`, `url`, `json`,
  `sku`, `pix`, `qr`, `ai`, `cnpj`) are fine. External provider payload keys (for
  example `txid` or `chargeId`) stay as the provider sends them only at adapter
  boundaries; internal names stay full. Migrations remain create-table/RLS batches
  with no incremental DDL; `spec/lint/migration_conventions_spec.rb` guards both
  migration shape and column naming.
- Follow RuboCop Rails Omakase; never disable a rule with `# rubocop:disable`.
  Comments explain *why* (lock, divisor, excluded clause, RLS constraint), not what
  the code does.
- Views must use `form_with` and `FormBuilder`; `form_tag`, loose `*_tag` helpers
  (`hidden_field_tag`, `check_box_tag`, `radio_button_tag`, ...), raw `<form>` and
  `button_to` in model flows are forbidden.
- Build reusable UI with ViewComponent + DaisyUI 5 and document it with previews in
  Lookbook.
- Never embed planning identifiers (`EPIC-*`, `STORY-*`, `TASK-*`) in executable
  code, config consumed by the app, locales, fixtures or comments; keep them in
  documentation/planning files only.
- `bin/ci_controller_writes` is a CI gate (`config/ci.rb`) that blocks `create!`,
  `update!`, `save!` and `destroy!` in `app/controllers`; controllers dispatch
  commands through `CommandBus`.
- Runtime screens and APIs must read persisted records or explicit user input; do not
  inject mock business data in controllers, views, helpers or Stimulus. Seeds and
  factories are development/test only.
- Performance: measure before and after; use one CTE query for panel aggregates,
  eager-load associations to avoid N+1 and add query-budget specs when list/dashboard
  query volume matters.
- Commits are small and atomic, one concern per commit, with specs, Rubocop,
  Brakeman, bundler-audit, npm audit and asset builds green before committing.

## Environment variables

See `.env.example` for the documented list. Main ones:

| Variable | Purpose |
| --- | --- |
| `DB_HOST`, `DB_PORT`, `DB_USERNAME`, `DB_PASSWORD` | PostgreSQL connection (defaults target Compose) |
| `DB_HOST_PORT`, `WEB_PORT`, `WUZAPI_HOST_PORT`, `KAFKA_HOST_PORT` | Host port mapping used by Compose |
| `KAFKA_BOOTSTRAP_SERVERS` | Kafka bootstrap servers (`kafka:9092` in Compose, `localhost:29093` from host) |
| `OUTBOX_STALE_PUBLISHING_AFTER_SECONDS`, `OUTBOX_FAILED_RETRY_AFTER_SECONDS`, `OUTBOX_MAX_PUBLISH_ATTEMPTS` | Outbox publication/reclaim/retry tuning (loaded at boot) |
| `TLD_LENGTH` | Subdomain suffix length (0 localhost, 1 `.com`, 2 `.com.br`) |
| `ACTIVE_RECORD_ENCRYPTION_*` | Encryption keys for tenant credentials (required in production; dev/test fall back to local keys) |
| `EMBEDDING_DIMENSIONS` | Catalog embedding size (default 768; must match the `products.embedding` column) |
| `EMBEDDING_PROVIDER` | Force `gemini` or `stub`; defaults to Gemini when `GEMINI_API_KEY` is set, stub otherwise |
| `GEMINI_API_KEY` | Gemini API key for `Ai::EmbeddingService` |
| `GEMINI_EMBEDDING_MODEL` | Gemini embedding model (default `text-embedding-004`) |
| `GEMINI_API_BASE_URL` | Gemini API base URL override |
| `INSTAGRAM_GRAPH_BASE_URL` | Instagram Graph API base URL including version (default `https://graph.facebook.com/v23.0`) |
| `INSTAGRAM_STUB` | `true` forces the fake Instagram client; `false` forces the real API; empty auto-stubs in dev/test when the tenant has no credentials |
| `STOREFRONT_BASE_URL` / `APP_BASE_URL` | Public base URL used in storefront links and captions (required in production) |
| `MEDIA_BASE_URL` | Public HTTPS base URL Instagram uses to download Active Storage media (defaults to `STOREFRONT_BASE_URL`) |
| `WUZAPI_URL`, `WUZAPI_ADMIN_TOKEN`, `WUZAPI_USER_TOKEN` | WhatsApp gateway (WuzAPI) |
| `PIX_PROVIDER`, `PIX_STUB` | Pix provider (`stub`, `asaas`, `mercadopago`); remote providers require tenant `payment_api_key` and never silently stub in production |
| `TRY_ON_PROVIDER`, `TRY_ON_STUB` | Virtual try-on provider (`gemini_image` in production, deterministic stub in dev/test unless overridden) |
| `TRY_ON_RETENTION_HOURS`, `TRY_ON_CONSENT_VERSION`, `TRY_ON_CONSENT_DAYS` | Try-on photo TTL and consent version/expiry defaults |
| `GEMINI_IMAGE_MODEL`, `GEMINI_IMAGE_API_BASE_URL` | Gemini image model and API base URL for try-on |
| `RESERVATION_TTL_MINUTES` | Stock reservation TTL before `Inventory::ExpireReservationsJob` |
| `OPS_OUTBOX_STUCK_AFTER_SECONDS`, `OPS_KAFKA_FRESHNESS_SECONDS`, `OPS_HEALTH_TOKEN` | `/up/ops` and `bin/rails ops:status` thresholds and optional bearer token |

## Production and Kamal

`config/deploy.yml` defines the `web` role (Puma/Thruster behind kamal-proxy probing
`/up`), the `job` role (`bin/jobs` for Solid Queue), the `consumer` role
(`bundle exec karafka server`) and `db`/`kafka`/`wuzapi` accessories. The database
accessory mounts the same init scripts used in development, so production also runs
Rails as the non-superuser `omni_moda_app` role with RLS enforced. Role-specific
`WEB_CONCURRENCY`/`JOB_CONCURRENCY` variables avoid conflicts; production assets are
built with development and test gems excluded.

Secrets are read from the deploy environment through `.kamal/secrets`:
`RAILS_MASTER_KEY`, `POSTGRES_PASSWORD`, `OMNI_MODA_DATABASE_PASSWORD`,
`WUZAPI_DB_PASSWORD`, `WUZAPI_ADMIN_TOKEN`, `WUZAPI_GLOBAL_ENCRYPTION_KEY`,
`GEMINI_API_KEY` and the three `ACTIVE_RECORD_ENCRYPTION_*` keys. Pin the WuzAPI image
tag before rollout; `latest` is intended for local development only. Validate the
deployment configuration with `bin/kamal config` before rolling out.

Operational probes and recovery procedures are documented in
`docs/ops/production-runbook.md`; use `/up/ops`, `bin/rails ops:status`,
`bin/rails ops:check` and `bin/rails ops:verify_database`.

The Dockerfile has three stages: `development` (used by Compose), `build` and the
final production image served by Thruster.

## CI

`.github/workflows/ci.yml` runs Brakeman, bundler-audit, RuboCop,
`bin/ci_controller_writes`, `bin/ci_architecture_audit`, `npm run build`,
`npm run build:css`, `npm audit --audit-level=high` and full RSpec against a
`pgvector/pgvector:pg18` service, including the same role/extension setup as
`docker/postgres/init`. `bin/ci` (`config/ci.rb`) runs setup, both asset builds,
`bin/ci_controller_writes`, `bin/ci_architecture_audit`, RSpec, RuboCop,
bundler-audit, `npm audit --audit-level=high` and Brakeman locally.

## Roadmap (next epics)

- EPIC-04: Instagram and WhatsApp messaging adapters, non-blocking webhooks
- EPIC-05: Hybrid RAG and deterministic SQL agent tools
- EPIC-06: Pessimistic-lock reservations, Pix/checkout payments, expiration job
- EPIC-07: AI virtual try-on with LGPD consent, rate limits and purging
