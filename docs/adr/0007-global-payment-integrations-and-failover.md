# ADR 0007 — Global payment integrations, routing and failover

## Status

Accepted

## Context

Payment provider credentials were stored per tenant and the checkout picked a
single provider from `tenants.payment_provider`. That made provider credentials a
tenant setting, prevented the platform from routing a payment method through
different providers and offered no redundancy when a provider was unavailable.
Pix and bank receiving data also must stay with the branch that receives the money,
not with provider credentials or tenant-wide settings.

## Decision

- `payment_integrations` is global application configuration (no `tenant_id`, no
  RLS). One row per provider (`stub`, `validapay`, `asaas`, `pagarme`) stores
  `active`, public `settings` jsonb (base URLs, timeouts, environment) and
  encrypted `credentials` (JSON). It is configured internally through
  `Payments::Commands::SaveIntegration`; changes emit secret-free
  `payment.integration_updated` platform events.
- `payment_routes` is global configuration mapping `payment_method`
  (`pix`, `boleto`, `card`, `all`) to an integration with `priority` and `enabled`.
  Routes are managed with `Payments::Commands::SaveRoute` and emit
  `payment.route_updated` platform events. Resolution tries specific method routes
  ordered by priority and then `all` routes; inactive integrations and disabled
  routes are skipped. Route validation rejects methods unsupported by the provider
  adapter.
- `Payments::Providers::Registry` declares adapter capabilities and builds adapters
  from an integration plus the current tenant/branch context. Stub and ValidaPay
  are implemented; Asaas and Pagar.me slots are registered with their capabilities
  and fail fast with `ConfigurationError` until their API contracts are added.
- `Payments::ChargeProcessor` orchestrates failover across the resolved route chain,
  records one tenant/branch-scoped (RLS) `payment_attempts` row per provider attempt,
  links the winning attempt to `pix_payments`, and returns the first success.
  Availability errors (network, 401/403, 408, 429, 5xx, missing configuration)
  fail over; payload/business 4xx errors do not. Ambiguous read timeouts/resets mark
  the attempt `unknown` and stop failover so a second charge is not created;
  `CreateOrderWithPix` enqueues `Payments::ReconcileAttemptJob` after commit.
  `AttemptReconciler` only confirms a provider lookup and never creates a second
  payment for an order that already has one.
- `Payments::CircuitBreaker` tracks consecutive availability failures per
  `payment_integration_id` in `Rails.cache`; after the threshold the circuit opens
  for a cooldown and the router skips the provider until a probe succeeds.
- `branches.payment_settings` is an encrypted text column holding the branch's
  receiving Pix key and bank data. No tenant payment columns remain; store-tenant
  admin payment settings were removed.
- Webhooks identify the provider in the path:
  `POST /webhooks/payments/:provider/:store_slug`. The provider must be in the
  registry and have a global integration; each adapter validates its own signature.
  Payment lookup is scoped by provider so events from a provider that did not win
  the charge are ignored. Confirmation remains non-blocking and idempotent.
- `GET /up/ops` exposes a secret-free `payments` block (integration circuit states,
  attempt totals by status/provider, failover count, stale `unknown` attempts and
  last failure time). An open circuit or stale unknown attempt degrades the probe.

## Consequences

- Provider credentials are no longer editable from the tenant admin and are shared
  by all tenants through application routing, matching the platform-level contract.
- Changes to integrations/routes are operational configuration and are audited via
  platform outbox events.
- Adding a real Asaas or Pagar.me adapter requires implementing its HTTP/webhook
  methods in the registered adapter class and adding contract specs; routing,
  capabilities, failover, attempts and circuit breaker already support it.
- Pending `unknown` attempts must be reconciled before retrying a Pix charge;
  operators can inspect them through `payment_attempts` and `/up/ops`.
