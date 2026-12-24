# OmniModa — agent notes

## Conventions

- All code, identifiers, migrations, routes, tests, commits and internal docs are in
  English. Portuguese is allowed only in comments, user-facing copy (through
  `config/locales/pt-BR.yml`) and proper domain terms (Pix, CNPJ, NF-e, SKU).
- `users.admin` is a **platform-wide OmniModa super admin** flag, not a tenant role.
  Never name it after the company. Tenant roles are `owner` and `staff` in
  `memberships.role`.
- Front-end packages use npm (no yarn). After changing Tailwind classes run
  `npm run build:css` on the host; JS uses `npm run build`.

## Multi-tenancy (do not bypass)

- Every business table gets `tenant_id`, a foreign key and an RLS policy with
  `ENABLE` + `FORCE ROW LEVEL SECURITY`:
  `USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::bigint)`
  and the same expression in `WITH CHECK`.
- Wrap all reads/writes on tenant tables in `TenantContext.with_tenant(tenant)`
  (or `ApplicationRecord.with_tenant`). It sets `Current.tenant` and runs
  `SET LOCAL app.current_tenant_id` inside a transaction; outside the block RLS fails
  closed (zero rows, writes rejected). Background jobs and webhooks must open their
  own tenant context. Controllers do it per request in `ApplicationController`.
- The Rails DB role (`omni_moda_app`) is NOSUPERUSER NOBYPASSRLS on purpose, so RLS is
  enforced in development, tests and production. Never run migrations or tests as
  `postgres`.
- The Rails query cache is not tenant-aware. Do not switch tenants inside one
  request; specs run under `ActiveRecord::Base.uncached`.

## Database

- `schema_format = :sql`; `db/structure.sql` is the source for test DB loads. RLS
  policies and pgvector columns do not round-trip through `schema.rb`.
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
  `Catalog::GenerateProductEmbeddingJob` opens its own `TenantContext`.
- Admin catalog lives under `/admin/products` (subdomain + membership required,
  Pundit `ProductPolicy` / `ProductVariantPolicy`). Public storefront is
  `/s/:store_slug` on the root domain, no login, and opens
  `TenantContext.with_tenant(tenant)` for the slug it resolves.
- After adding or removing Stimulus controllers, run
  `docker compose exec -T web bin/rails stimulus:manifest:update` (regenerates
  `app/javascript/controllers/index.js`), then `npm run build` on the host.

## Instagram publishing

- `social_posts` is a tenant table (RLS) with `media_type` and `status` enums backed
  by CHECK constraints. `photo_attachment_ids` selects Active Storage attachments
  (empty = all product photos); `video_url` feeds Reels and video Stories.
- `Social::InstagramClient` uses `INSTAGRAM_GRAPH_BASE_URL` (default
  `https://graph.facebook.com/v23.0`) and auto-stubs in dev/test when the tenant lacks
  `ig_user_id` / `instagram_access_token`; `INSTAGRAM_STUB=true|false` overrides.
  Tokens go in the `Authorization` header and are redacted from errors and inspect.
- `Social::PublishProductJob` polls by re-enqueueing itself (`poll_attempts` arg) and
  only enqueues after the `TenantContext` transaction commits. `Social::Urls` needs
  `STOREFRONT_BASE_URL`/`APP_BASE_URL` in production (`MEDIA_BASE_URL` for media).
- Compose builds a separate `omni_moda-worker` image: after changing `Gemfile.lock`,
  rebuild both (`docker compose build web worker`) and restart the worker after adding
  job classes.

## Architecture: CQRS, Command Bus and CTE queries (mandatory)

EPIC-04+ (messaging, Hybrid RAG agent, reservations, payments, virtual try-on)
must follow this architecture from the first commit. It is cloned from the
cidadaobr platform write contract: operational tables are the source of truth,
commands own writes, queries own complex reads, and there is no Event Sourcing
replay.

Folder layout (same as cidadaobr):

- `app/services/command_bus.rb`, `app/services/query_bus.rb` — dispatchers
  (`CommandBus.dispatch(Klass, **kwargs)`, `QueryBus.ask(Klass, **kwargs)`).
- `app/commands/application_command.rb` — base command (`self.call(**kwargs)`,
  `write_transaction`).
- `app/queries/application_query.rb` — base query (`self.call(**kwargs)`,
  `sanitize_with_fragments`).
- `app/commands/<infra_command>.rb` — infrastructure commands.
- `lib/<context>/commands/<verb>_<noun>.rb` — domain commands
  (`Catalog::Commands`, `Social::Commands`, future `Messaging::Commands`,
  `Reservations::Commands`, `Payments::Commands`, `TryOn::Commands`).
- `lib/<context>/errors.rb` — typed errors (`CODES`, `attr_reader :code`,
  `self.raise!(code)`).
- `app/queries/<read_model>.rb` — flat read model classes
  (`StorefrontCatalog`, `AdminProductCatalog`, future dashboards/projections).
- Specs: `spec/commands/<context>/<command>_spec.rb`,
  `spec/queries/<query>_spec.rb`, plus `spec/commands/application_command_spec.rb`
  and `spec/queries/application_query_spec.rb`.

Writes:

1. Controllers, APIs, jobs and webhooks dispatch a command through
   `CommandBus.dispatch(CommandClass, **kwargs)`; never `Model.create!`,
   `update!`, `destroy!` or multi-step mutations in controllers/jobs.
2. Commands inherit `ApplicationCommand`, take keyword arguments (existing
   records, tenant, attributes) and keep the write in `write_transaction`.
   `write_transaction` runs a savepoint and reapplies
   `SET LOCAL app.current_tenant_id`; without `Current.tenant` it falls back to a
   plain transaction and RLS fails closed. Requests/jobs still open
   `TenantContext.with_tenant(tenant)` around the dispatch.
3. Return a `Result = Data.define(...)` value object for expected outcomes
   (`success:`, entity). Validation failures return `success: false` with Active
   Record errors so forms can re-render. Invalid state transitions raise a typed
   error from `lib/<context>/errors.rb` and callers rescue it and map the `code`
   to a flash message.
4. Commands validate tenant ownership through scoped lookups/associations
   (`Current.tenant.products.find`, `tenant.social_posts.find`); never trust IDs
   from params across tenants.
5. Side effects stay explicit in the command (for example enqueueing the publish
   job after a successful save). Cross-context integration events go through an
   infrastructure command in `app/commands/` called inside the transaction.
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
   `ApplicationQuery.sanitize_with_fragments`. Never interpolate user input.
4. Every query touching tenant tables runs inside
   `TenantContext.with_tenant(tenant)`; outside it RLS returns zero rows. Query
   specs must prove cross-tenant isolation and that the query fails closed
   without tenant context.

Current reference implementations: `Catalog::Commands::CreateProduct`,
`UpdateProduct`, `DestroyProduct`, `AdjustVariantStock`,
`GenerateProductEmbedding`; `Social::Commands::CreatePost`, `PinHighlight`,
`RetryPublish`, `PublishProduct`, `MarkPostFailed`; `StorefrontCatalog` and
`AdminProductCatalog` with CTE queries.

## Development and verification

- Compose ports: web 3001 → 3000, db 55432 → 5432, wuzapi 8081 → 8080 (chosen to
  avoid other local stacks). Store URL: `http://demo.localhost:3001`.
- Rails dev `tld_length` is 0 so `demo.localhost` resolves the `demo` subdomain.
  `config.hosts << ".localhost"`. Production uses `TLD_LENGTH` (2 for `.com.br`).
- Run Rails commands and specs in the container:
  `docker compose exec -T web bundle exec rspec` (specs force `RAILS_ENV=test`).
- Membership factories need tenant context: use the `create_membership` /
  `within_tenant` helpers from `spec/support/tenant_helpers.rb`.
