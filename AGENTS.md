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

## Development and verification

- Compose ports: web 3001 → 3000, db 55432 → 5432, wuzapi 8081 → 8080 (chosen to
  avoid other local stacks). Store URL: `http://demo.localhost:3001`.
- Rails dev `tld_length` is 0 so `demo.localhost` resolves the `demo` subdomain.
  `config.hosts << ".localhost"`. Production uses `TLD_LENGTH` (2 for `.com.br`).
- Run Rails commands and specs in the container:
  `docker compose exec -T web bundle exec rspec` (specs force `RAILS_ENV=test`).
- Membership factories need tenant context: use the `create_membership` /
  `within_tenant` helpers from `spec/support/tenant_helpers.rb`.
