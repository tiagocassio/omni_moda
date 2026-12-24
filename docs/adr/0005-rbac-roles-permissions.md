# ADR 0005: RBAC with roles, permissions and permission actions

## Context

A string `memberships.role` enum cannot express branch-scoped access or new product
areas without code changes. OmniModa needs system role templates plus optional
tenant custom roles, and policies must authorize on concrete actions.

## Decision

- Replace the membership enum with relational RBAC: `permissions` (global reference,
  key/resource), `permission_actions` (global, one per permission + action),
  `roles` (nullable `tenant_id`: null means system template, non-null means custom
  tenant role; `scope_type` is `tenant` or `branch`), `role_permissions` (join grant),
  `memberships.role_id` and `membership_branches` (branch assignments).
- RLS: `roles`, `role_permissions`, `memberships` and `membership_branches` are
  protected; global system roles and their grants are visible to every tenant, custom
  rows are tenant-isolated. `permissions` and `permission_actions` are global
  reference tables like `tenants` and `users`.
- Seed system templates: `tenant_owner`, `branch_manager`, `sales_attendant` and
  `stock_operator` with mapped permission actions through `RbacSeeder`. The demo seed
  assigns `tenant_owner` to the demo owner and links the headquarters branch.
- `ApplicationPolicy#allowed?` authorizes via `membership.allows?(permission, action)`
  and checks branch access for records with a branch (`branches.id`, `branch_id`).
  `users.admin` remains the platform-wide super admin bypass.
- Branch-scoped memberships only see branch rows permitted by RLS
  (`app.current_scope = 'branch'` + `app.current_branch_ids` populated from
  `membership_branches`).

## Consequences

- Changing permissions is data, not a code deploy; policies remain thin declarative
  checks and are covered by Pundit specs for each role.
- Branch managers and attendants need at least one `membership_branches` row to see
  branch-scoped records; missing assignments fail closed.
