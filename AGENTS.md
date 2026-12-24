# OmniModa — agent notes

## Non-negotiable engineering and coding rules

### Generators first

- Any project file that a Rails generator knows how to create **MUST** be created with
  `bin/rails generate` and the appropriate generator (`model`, `migration`, `job`,
  `controller`, `scaffold`, `rspec:*`, `view_component:component`, etc.).
- Never hand-write or script those files. Only edit a file directly when no Rails
  generator exists for that file type (for example services, consumers, config files
  or infrastructure modules).
- The generator creates the migration, model, RSpec spec, factory, job spec or
  component preview according to `config.generators`; edit the generated files
  afterwards instead of replacing the generator step.

### Language and I18n

- Ruby and JavaScript code, identifiers, migrations, routes, tests, commits and
  internal docs are strictly in **`en-US`**.
- All UI copy and validation messages are in **`pt-BR` via I18n only**:
  `config/locales/pt-BR.yml` for screens, flashes and component previews, and
  `config/locales/models/*_pt-BR.yml` for model validation messages. Never hardcode
  Portuguese strings in views, controllers, helpers, models or components (only
  proper domain terms such as Pix, CNPJ, NF-e and SKU are allowed in code comments or
  English prose).

### Linter

- Follow **RuboCop Rails Omakase** (`bin/rubocop`). Never disable a RuboCop rule or
  add `# rubocop:disable` to make a file pass; fix the code instead.

### Comments

- Do not generate obvious comments explaining *what* the code does. Only comment
  *why*: the reason behind a divisor, a tax/pricing rate, a lock, an intentionally
  excluded clause or a security/RLS constraint.

### Forms

- Views **MUST** use `form_with` and `FormBuilder`. `form_tag`, loose `*_tag` helpers
  (`text_field_tag`, `check_box_tag`, `hidden_field_tag`, `radio_button_tag`, etc.)
  and raw `<form>` tags inside model flows are forbidden. Use `collection_check_boxes`,
  `radio_button`, `check_box`, `submit` and the other FormBuilder methods instead.
- Replace `button_to` with `form_with url: ..., method: ...` plus `form.submit` for
  model/action flows.
- Prefer the FormBuilder field components `Ui::TextFieldComponent`,
  `Ui::SelectFieldComponent` and `Ui::CheckboxFieldComponent` for form inputs; they
  render labels, hints and localized validation errors consistently.

### UI components and design system

- Build reusable UI elements with **ViewComponent + DaisyUI 5**, not duplicated ERB
  markup. Components live in `app/components/ui/`, inherit `ViewComponent::Base`,
  expose strict `VARIANTS`/size maps (unknown values raise) and normalize HTML
  options through `Ui::HtmlOptions`.
- Document every component with a `ViewComponent::Preview` in
  `spec/components/previews/ui/` and cover it with `spec/components/ui/` component
  specs. The Lookbook preview browser is the Storybook-style design-system UI,
  mounted at `/lookbook` in development only. Previews use I18n keys; previews must
  not hardcode Portuguese copy.
- Core components live under `app/components/ui/`: buttons/links (`ButtonComponent`,
  `LinkButtonComponent`), `BadgeComponent`, `AlertComponent`, `CardComponent`,
  `FormCardComponent`, `PageHeaderComponent`, `TextFieldComponent`,
  `SelectFieldComponent`, `CheckboxFieldComponent`, `IconComponent`,
  `ModalComponent`, `EmptyStateComponent` and `PaginationComponent`.
- Follow the official daisyUI Blueprint MCP workflow before changing daisyUI markup
  (setup expert, rules enforcer, component syntax expert, then quality inspector
  until finalization is allowed). Icons use Lucide through `app/javascript/icons.js`
  and `<i data-lucide="...">` / `Ui::IconComponent`; never copy SVG paths.
- Keep hand-written and component buttons at `btn-sm` (or square/circle chrome
  icon buttons). `spec/lint/button_size_spec.rb` enforces the standard across views
  and component templates.
- The design system follows the **Ateliê Editorial** identity: the default DaisyUI 5
  theme `omnimoda` in `app/assets/stylesheets/application.tailwind.css` (warm paper
  `base-100 #f7f4ef`, `base-200 #efeae2`, `base-300 #dfd9ce`, ink `#1a1817`, forest
  `primary #233329`, terracotta `secondary #b45a3c`, muted `accent #5c554e`; 1px
  borders, zero depth/noise, compact radii) and the `Fraunces`/`DM Sans`/`IBM Plex
  Mono` font tokens loaded in the application and Lookbook preview layouts. Use
  `font-display tracking-tight` for `h1`/page titles, `font-sans` for body copy,
  uppercase small `tracking-wide text-accent` labels, and `font-mono tabular-nums`
  for SKUs, prices (`R$`), stock counts, countdowns and order codes. Surfaces are
  flat: no drop shadows, gradients or pill-shaped primary actions. Prefer
  retail/atelier Lucide icons (`message-circle`, `tag`, `package`, `shirt`,
  `receipt-text`, `circle-check`, `user-round`, `sliders-horizontal`, `store`) and
  avoid AI-cliché icons (`sparkles`, `bot`, `wand-2`, `brain`). Copy stays pt-BR via
  I18n in plain fashion-retail language with direct infinitive actions ("Salvar
  peça", "Separar e gerar Pix", "Confirmar pagamento", "Assumir conversa"), replacing
  AI/SaaS jargon such as "Agente de IA", "Handoff humano", "Provador Virtual com IA",
  "Reserva TTL" and "Checkout Pix". The Admin carries the full identity; `/s/:store_slug`
  remains neutral with white hairline surfaces so each store's brand and product
  photography stay the hero. See `docs/adr/0006-design-system.md`.
- See `docs/adr/0006-design-system.md` for the full design-system decision record.

## Conventions

- `users.admin` is a **platform-wide OmniModa super admin** flag, not a tenant role.
  Never name it after the company.
- Tenant access is relational RBAC: `memberships.role_id` points to `roles` (global
  system templates such as `tenant_owner`, `branch_manager`, `sales_attendant` and
  `stock_operator`, or tenant-scoped custom roles), grants live in
  `role_permissions` → `permission_actions` → `permissions`, and branch-scoped roles
  are restricted through `membership_branches`. `ApplicationPolicy#allowed?`
  authorizes permission actions and branch access; `RbacSeeder.seed_system!` seeds
  the system templates. Never return to a string membership role enum. See
  `docs/adr/0005-rbac-roles-permissions.md`.
- Front-end packages use npm (no yarn). After changing Tailwind classes run
  `npm run build:css` on the host; JS uses `npm run build`. Tailwind scans views,
  helpers, JavaScript, components and component previews (`@source` entries in
  `app/assets/stylesheets/application.tailwind.css`).
- Persistence model: operational tables are the source of truth. Mutations go
  through commands and the `CommandBus`; complex reads/read models go through
  queries and the `QueryBus`; domain events go through the transactional outbox and
  Kafka; there is no Event Sourcing replay.
- Controller write gate: `bin/ci_controller_writes` fails if `app/controllers`
  contains `create!`, `update!`, `save!` or `destroy!`. Controllers dispatch
  commands instead. Run the gate in CI and before commits (`config/ci.rb`).
- Architecture audit gate: `bin/ci_architecture_audit` checks controllers for
  direct writes, commands for a missing `RecordDomainEvent` /
  `RecordGlobalPlatformEvent` call and event types outside the `KafkaTopics`
  allowlist, and `bin/kafka_create_topics` for missing canonical topics. Wire both
  gates into CI and `config/ci.rb`; see `docs/performance-standards.md` for the
  performance contract and `docs/adr/` for architecture decisions.
- Planning IDs: do **not** embed backlog identifiers (`EPIC-*`, `STORY-*`,
  `TASK-*`, including variants like `EPIC-05b`) in executable code or config
  consumed by the app: Ruby, Stimulus/JS, ERB, Rake tasks, `bin/*`, CI workflows,
  `config/locales/*.yml`, fixtures, OpenAPI specs, comments or `desc` strings.
  Use descriptive names instead. IDs are allowed only in documentation/planning
  artifacts: `docs/**/*.md`, `README.md`, `AGENTS.md`, `.github/ISSUES/*.md`.
  Verify with:
  `rg 'EPIC-[0-9]|TASK-[0-9]|STORY-[0-9]' app lib spec config bin vendor doc/api .github --glob '*.rb' --glob '*.yml' --glob '*.yaml' --glob '*.rake' --glob '*.sh' --glob '*.js' --glob '*.erb'`
- No mock/fake business data in runtime application code: controllers, views,
  helpers and Stimulus must read persisted database records or explicit user
  input. Seeds and factories are for development/CI only, never a hidden runtime
  source.
- Commit hygiene: small atomic commits, one concern per commit, no unrelated
  refactors. Specs, Rubocop, Brakeman, dependency audits and asset builds must be
  green before each commit. Never commit `.env*` (except `.env.example`), keys or
  credentials.

## Multi-tenancy and Row-Level Security (RLS) — do not bypass

The RLS stack lives in `lib/omni_moda/` (folder `omni_moda` because Zeitwerk
camelizes it to `OmniModa`):

- `OmniModa::TenantScope` — `Data.define(:tenant_id, :branch_ids, :scope)` with
  `TenantScope.from_tenant(tenant, branches:, scope:)` (accepts a `Tenant`, scope or
  id). `scope` is `tenant` or `branch`; IDs are UUID strings; branch IDs are
  normalized, sorted and unique; an empty branch list in branch scope fails closed.
- `OmniModa::TenantContext` — `thread_mattr_accessor :current` holding the scope.
  `OmniModa::TenantContext.with(tenant, branch: ..., branches: ..., scope: ...)`
  (alias `.with_tenant`) sets `Current.tenant`/`Current.branch` when given records,
  applies the session GUCs through `TenantScopeConnection.apply!`, and restores the
  previous scope or clears on exit (including on exceptions). `narrow!(tenant, ...)`
  tightens the active request scope after membership resolution without clearing it.
  Helpers: `current_or_raise!` (raises `OmniModa::Errors::MissingTenantScope`),
  `current_tenant_id`, `current_branch_ids`, `current_scope`, `branch_scope?`,
  `current_branch_id`. Direct calls in app code use `.with`.
- `OmniModa::TenantScopeConnection` — owns `TENANT_SETTINGS`
  (`app.current_tenant_id`, `app.current_branch_ids`, `app.current_scope`), `apply!`
  (session `SET`, idempotent via a fingerprint stored on the raw Postgres
  connection), `apply_local!` (`SET LOCAL` for writes), `clear!` (`RESET` + forget
  fingerprint, rescuing `ActiveRecord::StatementInvalid` on aborted transactions),
  `fingerprint_for` and `forget_applied!`.
- `OmniModa::TenantRls` — `apply_read_scope!`, `apply_write_scope!` and
  `write_transaction(tenant:, **options)`, which opens an AR connection
  transaction and applies `SET LOCAL` for the tenant/branch settings.
- `OmniModa::TenantRlsPolicies` — central policy standard. `ensure!` enables and
  forces RLS with the `tenant_isolation` policy on `TENANT_TABLES` plus any table
  discovered with a `tenant_id` column (excluding `tenants`); `enable!(table)` and
  `disable!(table)` are migration helpers; `tenant_table_policies_for(table)`
  generates the SQL. `TENANT_TABLES` includes `branches`, `roles`,
  `role_permissions`, `memberships`, `membership_branches`, `products`,
  `product_variants`, `social_posts`, `domain_events` and `outbox_messages`.
  `BRANCH_SCOPED_TABLES` (`branches`, `membership_branches`, `product_variants`,
  `social_posts`) use composite policies combining tenant isolation with
  `app.current_scope = 'tenant'` or branch membership in `app.current_branch_ids`.
  `roles` exposes global system templates (`tenant_id IS NULL`) plus tenant rows;
  `role_permissions` checks the parent role's tenant.

Policy standard — every business table gets `tenant_id`, a foreign key and:

```sql
ALTER TABLE <table> ENABLE ROW LEVEL SECURITY;
ALTER TABLE <table> FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS tenant_isolation ON <table>;
CREATE POLICY tenant_isolation ON <table>
  FOR ALL
  USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::uuid)
  WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::uuid);
```

- Only `tenants`, `users`, `permissions`, `permission_actions`,
  `kafka_processed_events`, `platform_events`, `platform_outbox_messages` and Active
  Storage tables are global without RLS. `kafka_processed_events` is global
  (consumer idempotency keyed by event UUID, topic and consumer group).
- New tenant table migrations (created with `bin/rails generate model` or
  `bin/rails generate migration`) must call `OmniModa::TenantRlsPolicies.enable!(table)`
  inside `up` (or add a refresh migration calling `OmniModa::TenantRlsPolicies.ensure!`),
  never hand-write divergent policy SQL. The MVP domain schema is split into
  atomic, single-responsibility migrations (plus pgvector and Active Storage);
  see **No incremental migrations before production data** under Database.
- Request integration: `TenantScopeMiddleware` resolves the tenant from the request
  subdomain via `Tenants::Resolver` before the controller and wraps the request in
  `OmniModa::TenantContext.with(tenant)`. `ApplicationController` includes
  `TenantRlsRequestScope`, whose around_action re-applies
  `OmniModa::TenantRls.apply_read_scope!` at the start of each action (covers reads
  after nested write transactions). Unknown store subdomains render 404; bare domain
  and reserved subdomains (`www`, `app`, `api`) run without a tenant. The public
  storefront `/s/:store_slug` on the root domain opens its own
  `OmniModa::TenantContext.with(tenant)`. `ApplicationController#require_membership`
  narrows the active scope to the membership's assigned branches with
  `OmniModa::TenantContext.narrow!` (`scope: "branch"` for branch-scoped roles,
  `scope: "tenant"` for tenant-wide roles and platform super admins); `current_branch`
  exposes the selected branch. Every tenant starts with a headquarters branch created
  by `Tenant#create_headquarters_branch!`.
- Transaction integration: `config/initializers/tenant_rls_transaction.rb` prepends
  `ActiveRecord::Base.transaction`; whenever a tenant context is active it applies
  `SET LOCAL app.current_tenant_id` inside the transaction (opt out with
  `skip_tenant_rls: true`). `ApplicationCommand#write_transaction` calls
  `OmniModa::TenantRls.write_transaction` when a scope is current, else falls back to
  a plain AR transaction (RLS fails closed). Direct command calls in specs must be
  wrapped in `within_tenant(tenant)`.
- Background jobs, Kafka consumers, webhooks and seeds must open their own
  `OmniModa::TenantContext.with(tenant)` before any tenant-table query. Consumers
  derive the tenant from the envelope's `tenant_id`; outbox publishing iterates
  tenants explicitly.
- The Rails DB role (`omni_moda_app`) is NOSUPERUSER NOBYPASSRLS on purpose, so RLS
  is enforced in development, tests and production. Never run migrations or tests as
  `postgres`. RLS isolation specs skip when the current role bypasses RLS and must
  prove cross-tenant isolation and fail-closed behavior (zero rows, rejected
  inserts/updates/deletes). Use `spec/models/tenant_rls_spec.rb`,
  `spec/lib/omni_moda/` and the existing isolation specs as references.
- The Rails query cache is not tenant-aware. Do not switch tenants inside one
  request; specs run under `ActiveRecord::Base.uncached`. `TenantScopeConnection`
  resets session settings when contexts end so pooled connections do not leak.

## Apache Kafka and transactional outbox (mandatory)

Kafka carries **CQRS domain events**; Solid Queue carries background work (image
processing, embeddings, Instagram polling, outbox publishing). Never call
`Karafka.producer` from controllers or jobs directly for domain events.

- Broker: Apache Kafka in KRaft mode (`apache/kafka:4.3.1`) in `compose.yaml`, host
  port `29093` → container `29092`, internal listener `kafka:9092`; avoid port 29092
  used by other local stacks. `consumer` service runs `bundle exec karafka server`.
  Topics are created with `bin/kafka_create_topics`.
- Topics: `OmniModa::KafkaTopics` in `lib/omni_moda/kafka_topics.rb` is the canonical
  contract with explicit `EVENT_TO_TOPIC`, `ROUTED`, `PUBLISH_ONLY` and `ALL`
  allowlists (hyphen-separated ASCII only, same string for `event_type` and Kafka
  topic): `domain-outbox`, `platform-event`, `product-created`, `product-updated`,
  `product-destroyed`, `product-variant-stock-adjusted`,
  `product-embedding-generated`, `social-post-created`,
  `social-post-retry-requested`, `social-highlight-pinned`,
  `social-post-published`, `social-post-failed`, `branch-created`, `branch-updated`,
  `membership-role-assigned`. Branch and membership events are publish-only for now.
  `topic_for` raises `OmniModa::Errors::UnknownEventType` for unmapped types;
  `RecordDomainEvent`, `RecordGlobalPlatformEvent`, `OutboxPublisher` and
  `PlatformOutboxPublisher` validate before enqueue/publish. `bin/kafka_create_topics`
  creates every canonical topic and `bin/ci_architecture_audit` compares the list.
- Envelope: `OmniModa::EventEnvelope` (`Data.define`) with `event_id` (UUID v4 from
  `domain_events.id` or `platform_events.id`), `tenant_id` (nil for platform events),
  `branch_id` (optional traceability), `aggregate_type`, `aggregate_id`, `event_type`,
  `payload`, `occurred_at` (ISO8601). `EventEnvelope.from_platform_event` builds the
  non-tenant envelope. Payloads must never contain credentials, tokens or secrets.
- Transactional outbox (at-least-once, consumer dedupes):
  - Domain commands dispatch the infrastructure command `RecordDomainEvent` inside
    the same `write_transaction` as the mutation. It computes the per-aggregate
    version, appends an immutable `DomainEvent` (`domain_events`, append-only,
    unique aggregate/version index, RLS), creates the matching `OutboxMessage`
    (`outbox_messages`, status `pending`, RLS) with the envelope payload, retrying
    savepoints on aggregate-version collisions.
  - `OutboxPublisher` sweeps every tenant under `OmniModa::TenantContext`, claims
    with `FOR UPDATE SKIP LOCKED`, produces synchronously via
    `Karafka.producer.produce_sync(topic:, payload:, key: event_id)`, tracks
    `publishing_claimed_at`/`kafka_sent_at`, reclaims stale `publishing` claims,
    retries failed messages up to `OUTBOX_MAX_PUBLISH_ATTEMPTS` and permanently
    fails invalid payloads. A crash after produce may duplicate; consumers dedupe by
    `event_id`.
  - `PublishOutboxMessagesJob` runs from Solid Queue recurring tasks every minute
    (`config/recurring.yml`); it publishes the platform pipeline
    (`PlatformOutboxPublisher.publish_pending!`) before the tenant pipeline. `rake
    outbox:publish` and `rake outbox:retry_failed` are operational entry points
    (`OUTBOX_RETRY_FAILED_FORCE=true` resets attempts).
  - Platform-scoped outbox (ADR-0004): `platform_events` and
    `platform_outbox_messages` are global (no tenant, no RLS). Commands dispatch
    `RecordGlobalPlatformEvent` in a plain transaction; `PlatformOutboxPublisher`
    claims/retries/permanently fails with the same semantics and publishes with
    `Karafka.producer.produce_sync`; unmapped event types fail fast.
  - `config/initializers/outbox_notifications.rb` logs `outbox.publish_failed`
    instrumentation events. Outbox env vars are read at boot: restart web/worker
    after changing `OUTBOX_*` values.
- Consumers: `ApplicationConsumer` parses `message.raw_payload` (poison envelopes are
  logged and marked consumed), opens `OmniModa::TenantContext` for `tenant_id` and
  branch scope when `branch_id` is present, takes a per-event
  `pg_advisory_xact_lock`, skips already-seen events and records
  `KafkaProcessedEvent` (unique on `event_id`, `topic`, `consumer_group`) in the
  same transaction as the handler. `DomainOutboxConsumer` handles `domain-outbox`;
  `DomainEventConsumer` handles the domain event topics; `PlatformEventConsumer` is
  the non-tenant consumer base for `platform-event` (opens no tenant context);
  routes live in `karafka.rb` and use `KarafkaApp.config.client_id`.
- `karafka.rb` at the project root configures `KarafkaApp` (`KAFKA_BOOTSTRAP_SERVERS`,
  client id `omni_moda`); do not create a second Karafka app. `config/initializers/karafka.rb`
  only prewarms the producer in development/test. `karafka-web` is installed in the
  development group and configured in `karafka.rb` with `Karafka::Web.setup` /
  `enable!` in development; rebuild web/worker/consumer after changing
  `Gemfile.lock`. See `docs/adr/0003-kafka-topics-and-outbox.md` and
  `docs/adr/0004-platform-outbox.md`.

## Database

- `schema_format = :sql`; `db/structure.sql` is the source for test DB loads. RLS
  policies, pgvector columns and the `next_domain_event_version` SECURITY DEFINER
  function do not round-trip through `schema.rb`. The MVP schema is built by
  atomic migrations — one table/function/policy batch per file — in strict
  dependency order (plus pgvector and Active Storage). For a clean bootstrap run
  `bin/rails db:drop db:create db:migrate db:seed` in the container and
  regenerate `db/structure.sql` with `bin/rails db:schema:dump`.
- **Generators first**: create every table/model/job/controller/component/spec with
  `bin/rails generate` (`model`, `migration`, `job`, `view_component:component`,
  `rspec:*`) before editing; do not hand-write files a generator supports.
- **Single-responsibility migrations**: every migration must have one responsibility
  — one table creation, one function/helper, or one RLS policy batch per file. Never
  create giant all-in-one migrations or group multiple unrelated `create_table`
  statements in the same migration; generate each migration with
  `bin/rails generate migration` and keep strict dependency order.
- **No incremental migrations before production data**: while OmniModa has no
  production data, never add migrations that alter existing tables or add isolated
  indexes (`add_column`, `remove_column`, `remove_columns`, `change_table`,
  `update_table`, `rename_column`, `rename_table`, `change_column`, standalone
  `add_index`/`remove_index`, `add_reference`/`remove_reference`, etc.). Fold new
  columns, constraints and indexes directly into the table's original `create_table`
  migration and delete the temporary add/remove migration; keep only table-creation
  `create_*` migrations and RLS policy `enable_*` batches in `db/migrate`. Reshape
  migrations by moving `db/structure.sql` aside, rebuilding the database from
  migration files and regenerating `db/structure.sql`.
- **Provider-agnostic schema naming**: never name database columns after external
  tools or providers (for example `wuzapi_base_url`, `wuzapi_token`, `validapay_*`,
  `asaas_*`). Use generic channel/domain columns (`whatsapp_base_url`,
  `whatsapp_access_token`) or JSONB `settings`/encrypted `credentials` columns for
  provider-specific data; integration names belong in adapter code and data rows,
  not schema identifiers. `spec/lint/migration_conventions_spec.rb` guards this
  and the no-incremental-migrations rule.
- **Full-word identifiers and schema names**: never abbreviate words in Ruby/JS
  identifiers, database columns, routes, JSON keys or tests (`txid` ->
  `transaction_id`, `ig_media_id` -> `instagram_media_id`, `latency_ms` ->
  `latency_milliseconds`, `external_customer_ref` -> `external_customer_reference`,
  `opt_in_tryon_at` -> `opt_in_try_on_at`). Standard acronyms and domain terms (`id`,
  `url`, `json`, `sku`, `pix`, `qr`, `ai`, `cnpj`) are fine. External provider
  payload keys (for example `txid` or `chargeId`) stay as the provider sends them
  only at adapter boundaries; internal names stay full.
  `spec/lint/migration_conventions_spec.rb` guards abbreviated column names.
- **UUID primary and foreign keys**: all domain tables and Active Storage tables use
  UUID primary and foreign keys with PostgreSQL 18 native `uuidv7()` defaults; never
  add sequential `bigint` IDs to domain tables. Rails generators default to
  `primary_key_type: :uuid` (`config/application.rb`). RLS GUCs and policies cast
  tenant/branch IDs as `::uuid` and `::uuid[]`. Solid Queue/Cache/Cable tables remain
  gem-managed schemas with their upstream key types.
- When reshaping migrations before production, temporarily move `db/structure.sql`
  aside so the database is rebuilt from the migration files, then regenerate
  `db/structure.sql` with `bin/rails db:schema:dump`; otherwise Rails can load the
  stale SQL schema on a fresh database and skip or conflict with the new migrations.
- `pg_dump` is version 18 from PGDG (Debian trixie) in the image. Dumps use
  `--no-comments` (`config/initializers/schema_dump.rb`) because
  `COMMENT ON EXTENSION vector` fails for the non-superuser app role.
- pgvector is installed in `template1` by `docker/postgres/init/02-extensions.sql`;
  roles by `01-roles.sh` (roles run first).
- Solid Queue/Cache/Cable schemas are migrations in `db/{queue,cache,cable}_migrate`
  with `schema_dump: false`. `config/cache.yml` needs `database: cache` in development.
- `db:prepare` creates/migrates all four dev databases and seeds `demo` tenant +
  `owner@omnimoda.test` / `password123`.

## Catalog and storefront

- `products` / `product_variants` are tenant tables with RLS. Active Storage tables
  (`active_storage_*`) are global and polymorphic, so they have no RLS.
- `products.tags` is a `text[]` column. Do not assign a comma-separated string
  directly to it — Active Record's Postgres array cast mangles the value. Use
  `Product#tags_list=` (form input) or `Product.parse_tags`.
- Uniqueness validations (`slug`, `sku`) query the table, so they only see existing
  rows inside a tenant context. In specs, wrap `record.valid?` calls in
  `within_tenant(tenant)`.
- Embeddings: `Ai::EmbeddingService` uses Gemini when `GEMINI_API_KEY` is set and a
  deterministic stub otherwise (`EMBEDDING_PROVIDER` forces one). The column is
  `vector(EMBEDDING_DIMENSIONS)` (default 768) with an HNSW `vector_cosine_ops` index.
  `Catalog::GenerateProductEmbeddingJob` opens its own `OmniModa::TenantContext`.
- Admin catalog lives under `/admin/products` (subdomain + membership required,
  Pundit `ProductPolicy` / `ProductVariantPolicy`). Public storefront is
  `/s/:store_slug` on the root domain, no login, and opens
  `OmniModa::TenantContext.with(tenant)` for the slug it resolves.
- After adding or removing Stimulus controllers, run
  `docker compose exec -T web bin/rails stimulus:manifest:update` (regenerates
  `app/javascript/controllers/index.js`), then `npm run build` on the host.

## Instagram publishing

- `social_posts` is a tenant table (RLS) with `media_type` and `status` enums backed
  by CHECK constraints. `photo_attachment_ids` selects Active Storage attachments
  (empty = all product photos); `video_url` feeds Reels and video Stories.
- `Social::InstagramClient` uses `INSTAGRAM_GRAPH_BASE_URL` (default
  `https://graph.facebook.com/v23.0`) and auto-stubs in dev/test when the tenant lacks
  `instagram_user_id` / `instagram_access_token`; `INSTAGRAM_STUB=true|false` overrides.
  Tokens go in the `Authorization` header and are redacted from errors and inspect.
- `Social::PublishProductJob` polls by re-enqueueing itself (`poll_attempts` arg) and
  only enqueues the poll after the `OmniModa::TenantContext.with` block closes.
  `Social::Urls` needs `STOREFRONT_BASE_URL`/`APP_BASE_URL` in production
  (`MEDIA_BASE_URL` for media).
- Compose builds a separate `omni_moda-worker` image: after changing `Gemfile.lock`,
  rebuild both (`docker compose build web worker`) and restart the worker after adding
  job classes. The `consumer` service uses the same development image and runs
  Karafka; restart it after changing routes or consumer classes.

## Architecture: CQRS, Command Bus and CTE queries (mandatory)

All new work must follow this architecture from the first commit: operational
tables are the source of truth, commands own writes, queries own complex reads, and
there is no Event Sourcing replay.

Folder layout:

- `app/services/command_bus.rb`, `app/services/query_bus.rb` — dispatchers
  (`CommandBus.dispatch(Klass, **kwargs)`, `QueryBus.ask(Klass, **kwargs)`).
- `app/commands/application_command.rb` — base command (`self.call(**kwargs)`,
  `write_transaction`).
- `app/queries/application_query.rb` — base query (`self.call(**kwargs)`,
  `sanitize_with_fragments`).
- `app/commands/<infra_command>.rb` — infrastructure commands (`RecordDomainEvent`,
  `RecordGlobalPlatformEvent`; `PublishOutboxMessagesJob` lives in `app/jobs/`).
- `lib/branches/commands/` — `Branches::Commands::CreateBranch` and `UpdateBranch`
  (emit `branch.created`/`branch.updated` with `metadata.branch_id`);
  `lib/memberships/commands/assign_role.rb` — `Memberships::Commands::AssignRole`
  (replaces branch assignments and emits `membership.role_assigned`).
- `lib/<context>/commands/<verb>_<noun>.rb` — domain commands
  (`Catalog::Commands`, `Social::Commands`, future `Messaging::Commands`,
  `Reservations::Commands`, `Payments::Commands`, `TryOn::Commands`).
- `lib/<context>/errors.rb` — typed errors (`CODES`, `attr_reader :code`,
  `self.raise!(code)`).
- `app/queries/<read_model>.rb` — flat read model classes
  (`StorefrontCatalog`, `AdminProductCatalog`, future dashboards/projections).
- `app/consumers/` — Karafka consumers (`ApplicationConsumer`, `DomainOutboxConsumer`,
  `DomainEventConsumer`).
- `lib/omni_moda/kafka_topics.rb`, `lib/omni_moda/event_envelope.rb` — Kafka
  contract and envelope.
- Specs: `spec/commands/<context>/<command>_spec.rb`,
  `spec/queries/<query>_spec.rb`, `spec/services/outbox_publisher_spec.rb`,
  `spec/consumers/application_consumer_spec.rb`, plus
  `spec/commands/application_command_spec.rb` and
  `spec/queries/application_query_spec.rb`.

Writes:

1. Controllers, APIs, jobs and webhooks dispatch a command through
   `CommandBus.dispatch(CommandClass, **kwargs)`; never `Model.create!`,
   `update!`, `destroy!` or multi-step mutations in controllers/jobs. The
   `bin/ci_controller_writes` gate enforces this for controllers.
2. Commands inherit `ApplicationCommand`, take keyword arguments (existing
   records, tenant, attributes) and keep the write in `write_transaction`.
   `write_transaction` uses `OmniModa::TenantRls.write_transaction` when a tenant
   scope is current (opening a transaction and applying `SET LOCAL
   app.current_tenant_id`; `requires_new: true` works for nested savepoints) and
   otherwise falls back to a plain `ActiveRecord::Base.transaction`, where RLS fails
   closed. Requests/jobs still wrap the dispatch in `OmniModa::TenantContext.with`.
3. Return a `Result = Data.define(...)` value object for expected outcomes
   (`success:`, entity). Validation failures return `success: false` with Active
   Record errors so forms can re-render. Invalid state transitions raise a typed
   error from `lib/<context>/errors.rb` and callers rescue it and map the `code`
   to a flash message.
4. Commands validate tenant ownership through scoped lookups/associations
   (`Current.tenant.products.find`, `tenant.social_posts.find`); never trust IDs
   from params across tenants.
5. Side effects stay explicit in the command (for example enqueueing the publish
   job after a successful save) and domain events are recorded with
   `CommandBus.dispatch(RecordDomainEvent, ...)` inside the same transaction as the
   write. Cross-context integration events go through an infrastructure command in
   `app/commands/` called inside the transaction.
6. A command called directly in specs must run inside `within_tenant(tenant)`.

Reads:

1. Simple reads (show pages, lookups) may use ActiveRecord scopes in
   controllers, always inside the tenant context.
2. Dashboards, filtered/searchable lists and read models live in `app/queries/`
   and are called through `QueryBus.ask`. Queries inherit `ApplicationQuery`,
   normalize params, and return a `Result = Data.define(...)` DTO — never raw
   hashes to views.
3. CTE SQL style (PostgreSQL 18): heredoc `SQL` constants with `WITH ...`, named
   binds passed through `ActiveRecord::Base.sanitize_sql_array` (via
   `sanitize_with_fragments`), and prebuilt SQL fragments (for example
   `relation.select(:id).to_sql`) only through `{{name}}` placeholders of
   `ApplicationQuery.sanitize_with_fragments`. Never interpolate user input;
   `sanitize_sql_like` search values.
4. Every query touching tenant tables runs inside `OmniModa::TenantContext.with`;
   outside it RLS returns zero rows. Query specs must prove cross-tenant isolation
   and that the query fails closed without tenant context.

Current reference implementations: `Catalog::Commands::CreateProduct`,
`UpdateProduct`, `DestroyProduct`, `AdjustVariantStock`,
`GenerateProductEmbedding`; `Social::Commands::CreatePost`, `PinHighlight`,
`RetryPublish`, `PublishProduct`, `MarkPostFailed`;
`Branches::Commands::CreateBranch`, `UpdateBranch`;
`Memberships::Commands::AssignRole`; `StorefrontCatalog` and
`AdminProductCatalog` with CTE queries and `spec/queries/query_budget_spec.rb`;
`RecordDomainEvent`, `RecordGlobalPlatformEvent`, `OutboxPublisher`,
`PlatformOutboxPublisher`, `ApplicationConsumer`, `PlatformEventConsumer`,
`DomainOutboxConsumer` and `DomainEventConsumer` for Kafka/outbox.

## Performance and testing standards

- Measure before and after in the same scope before optimizing. For dashboards and
  panel aggregates use one CTE query instead of per-row queries; never load rows in a
  loop when a JOIN/CTE or eager load (`includes`/`preload`) avoids N+1. Query-budget
  specs are required when changing list/dashboard queries with volume.
- RSpec conventions: command specs live in `spec/commands/<context>/`, run inside
  `within_tenant`, and assert Result success/errors, persisted state, enqueued jobs
  and outbox/domain events; query specs live in `spec/queries/`, assert DTOs,
  filters/search, tenant isolation and fail-closed behavior; RLS specs include the
  role bypass guard from `spec/models/tenant_rls_spec.rb`; job specs use the ActiveJob
  test adapter and WebMock; consumer specs stub `messages`, `topic`, `mark_as_consumed`
  and `Karafka.producer`; request specs use `host! "demo.example.com"` and `let!`
  for the tenant when needed.
- Component specs live in `spec/components/ui/` with `type: :component` and
  `render_inline`; previews live in `spec/components/previews/ui/` and are rendered
  by Lookbook in development.
- Security: never log or store access tokens, passwords or secrets; redact tokens
  from client errors and `inspect`; Kafka payloads carry IDs and business fields,
  never credentials; keep Active Storage content-type/size validations; Brakeman,
  `bin/bundler-audit` (uses `config/bundler-audit.yml`) and npm audit must stay
  clean. The only current ignore is the dev-only Lookbook transitive `css_parser`
  advisory; Lookbook is absent from production images.

## Development and verification

- Compose ports: web 3001 → 3000, db 55432 → 5432, wuzapi 8081 → 8080,
  kafka 29093 → 29092 (chosen to avoid other local stacks). Store URL:
  `http://demo.localhost:3001`; Lookbook: `http://localhost:3001/lookbook` (development).
- **Generators first**: never hand-write models, migrations, jobs, components or
  their specs when `bin/rails generate` can create them. Examples:
  `docker compose exec -T web bin/rails generate model Foo ...`,
  `docker compose exec -T web bin/rails generate view_component:component Ui::Foo ... --preview --preview-path spec/components/previews`.
- Rails dev `tld_length` is 0 so `demo.localhost` resolves the `demo` subdomain and
  production uses `TLD_LENGTH` (2 for `.com.br`); `config.hosts << ".localhost"`.
- Run Rails commands and specs in the container:
  `docker compose exec -T web bundle exec rspec` (specs force `RAILS_ENV=test`).
- Membership factories need tenant context: use the `create_membership` /
  `within_tenant` helpers from `spec/support/tenant_helpers.rb`.
- Kafka local workflow: `docker compose up -d kafka`, then `bin/kafka_create_topics`;
  publish pending outbox with `docker compose exec -T web bin/rails outbox:publish`
  or wait for the recurring `PublishOutboxMessagesJob`; run consumers with
  `docker compose up -d consumer`.
- Before committing run: `docker compose exec -T web bundle exec rspec`,
  `bin/ci_controller_writes`, `bin/ci_architecture_audit`,
  `bundle exec rubocop`, `bundle exec brakeman --quiet --no-pager --exit-on-warn
  --exit-on-error`, `bin/bundler-audit check --update`,
  `npm audit --audit-level=high`, `npm run build` and `npm run build:css` (host).
  RSpec includes hierarchical RLS cross-tenant/cross-branch isolation
  (`spec/models/hierarchical_branch_rls_spec.rb`), RBAC policy specs,
  `DomainEventVersionFunction`, platform outbox, topic allowlist, query budgets,
  component specs and `spec/lint/button_size_spec.rb`.
- Operations: see `docs/ops/production-runbook.md` for outbox recovery, stuck
  claims, Kafka lag, RLS role verification and `pg_dump --no-comments`; decide
  architecture changes through `docs/adr/`.
