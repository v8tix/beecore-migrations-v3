# Deilora ecosystem standards

Cross-service conventions for the beecore-* microservices. Lives here (not in
one service's repo) because migrations/seed data is the one place every
service's schema and reference data actually converges.

## Enum-like constant values: UPPER_SNAKE_CASE

Any fixed, finite string value used as an enum/constant -- a role name, a
permission name, a lifecycle status -- is `UPPER_SNAKE_CASE`, no exceptions.

Verified against the actual codebase (not assumed) before writing this down:

| Source | Values |
|---|---|
| `PermissionMiddleware("...")` calls, every service's `routes.go` | `MANAGE_USERS`, `MANAGE_STORES`, `MANAGE_BASKETS`, `MANAGE_ORDERS`, `MANAGE_PAYMENTS`, `MANAGE_PRODUCTS`, `MANAGE_ADDRESSES`, `MANAGE_INVOICES`, `BUY_PRODUCTS` |
| `beecore-ordering/cmd/api/internal/domain/order_status.go` | `OrderStatus`: `PENDING`, `REJECTED`, `APPROVED`, `IN-PROGRESS`, `READY`, `COMPLETED`, `CANCELLED` |
| `beecore-baskets/cmd/api/internal/domain/basket_status.go` | `BasketStatus`: `OPEN`, `CANCELED`, `CHECKED_OUT` |

`users.roles.name` (`STORE_ADMIN`, `STORE_BUYER`) follows this too, for
consistency, even though no service currently compares a role by name --
every role lookup goes through its fixed UUID (see
`beecore-eda/config.go`'s `StoreAdminID`/`StoreBuyerID`). The name column is
effectively a label, but a label that's inconsistent with every other
constant in the system is still a bug waiting to surface the day something
*does* start comparing it.

There's no single industry-wide rule here -- some stacks (Rails'
`ActiveRecord::Enum`, for instance) default to lowercase. What matters is
picking one case and never mixing it within a project; `UPPER_SNAKE_CASE` is
simply what every other constant in this ecosystem already uses, so new ones
follow it rather than introduce a second convention.

## Migrations define schema, never data

A migration (`local/migrations/*.up.sql`) creates/alters tables, indexes,
constraints, extensions. It never `INSERT`s rows.

**Why:** data -- even small reference data like RBAC roles and permissions --
is environment-specific (local, k3d, staging, prod each need their own admin
user, their own credentials) and changes on a different cadence than schema.
Baking it into a migration couples the two: a migration runs exactly once per
environment and is meant to be replayed identically everywhere, but seed data
needs to differ per environment and be rerunnable independently of schema
changes.

Seed data belongs in `local/scripts/{local,k3d}/seed_db.sh` (or the
equivalent prod tooling), run as a separate step after migrations apply.

**Known violation, fixed 2026-11-28:** `000002_create_users_schema.up.sql`
had the RBAC seed data (roles, permissions, role_permissions, the admin
user) inserted directly in the migration, duplicating -- with diverging
values -- what `seed_db.sh` already inserted separately. Running both against
the same database would have hit a primary-key conflict on `users.users`.
Resolved by removing the `INSERT`s from the migration and consolidating on
`seed_db.sh` as the single source for that data, using the more complete
version (it had the admin user's full profile, including a password hash
already verified against `CheckHash`) with names corrected to this doc's
casing standard.
