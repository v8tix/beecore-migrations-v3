CREATE TABLE users.users
(
    id            TEXT NOT NULL,
    dni           TEXT,
    first_name    TEXT NOT NULL,
    last_name     TEXT NOT NULL,
    email         TEXT NOT NULL UNIQUE,
    password      TEXT NOT NULL,
    birthday      TEXT,
    genre         TEXT,
    phone         TEXT,
    img_url       TEXT,
    website       TEXT,
    enabled       BOOLEAN NOT NULL,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (id)
);

CREATE TABLE users.addresses (
    id                  TEXT NOT NULL,
    user_id             TEXT NOT NULL REFERENCES users.users(id) ON DELETE CASCADE,
    type                TEXT NOT NULL,
    country             TEXT NOT NULL,
    state               TEXT NOT NULL,
    city                TEXT NOT NULL,
    postal_code         TEXT NOT NULL,
    main_street         TEXT NOT NULL,
    secondary_street    TEXT NOT NULL,
    numeration          TEXT NOT NULL,
    phone               TEXT NOT NULL,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (id)
);

CREATE INDEX idx_addresses_user_id ON users.addresses (user_id);
CREATE INDEX idx_addresses_user_id_id ON users.addresses (user_id, id);

CREATE TABLE users.inbox
(
    id          TEXT NOT NULL,
    name        TEXT NOT NULL,
    subject     TEXT NOT NULL,
    data        BYTEA NOT NULL,
    received_at TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (id)
);

CREATE TABLE users.outbox
(
    id             TEXT NOT NULL,
    name           TEXT NOT NULL,
    subject        TEXT NOT NULL,
    data           BYTEA NOT NULL,
    retry_count    INT DEFAULT 0,
    last_retry_at  TIMESTAMPTZ,
    next_retry_at  TIMESTAMPTZ,
    failed         BOOLEAN NOT NULL DEFAULT FALSE,
    published_at   TIMESTAMPTZ,
    aggregate_id   TEXT NOT NULL DEFAULT '',
    id_hash        BIGINT GENERATED ALWAYS AS (fnv32a(aggregate_id)) STORED,
    PRIMARY KEY (id)
);

CREATE INDEX users_unpublished_idx ON users.outbox (published_at) WHERE published_at IS NULL;
CREATE INDEX users_partition_unpublished_idx ON users.outbox (id_hash, id) WHERE published_at IS NULL;
CREATE INDEX users_failed_idx ON users.outbox (aggregate_id) WHERE failed = TRUE;

CREATE TABLE users.roles
(
    id         TEXT NOT NULL PRIMARY KEY,
    name       TEXT NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE users.permissions
(
    id         TEXT NOT NULL PRIMARY KEY,
    name       TEXT NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE users.user_roles
(
    user_id    TEXT REFERENCES users.users (id),
    role_id    TEXT REFERENCES users.roles (id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, role_id)
);

CREATE TABLE users.role_permissions
(
    role_id       TEXT REFERENCES users.roles (id),
    permission_id TEXT REFERENCES users.permissions (id),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (role_id, permission_id)
);

CREATE INDEX IF NOT EXISTS idx_role_permissions_role ON users.role_permissions(role_id);
CREATE INDEX IF NOT EXISTS idx_role_permissions_permission ON users.role_permissions(permission_id);

CREATE TABLE users.role_hierarchy
(
    parent_role_id TEXT REFERENCES users.roles (id),
    child_role_id  TEXT REFERENCES users.roles (id),
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (parent_role_id, child_role_id)
);

CREATE INDEX IF NOT EXISTS idx_role_hierarchy_parent ON users.role_hierarchy(parent_role_id);
CREATE INDEX IF NOT EXISTS idx_role_hierarchy_child ON users.role_hierarchy(child_role_id);

CREATE TABLE users.resources
(
    id         TEXT NOT NULL PRIMARY KEY,
    name       TEXT NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE users.audit_logs
(
    id          TEXT NOT NULL PRIMARY KEY,
    user_id     TEXT REFERENCES users.users (id),
    action      TEXT,
    resource_id TEXT REFERENCES users.resources (id),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE users.tokens
(
    id         TEXT NOT NULL PRIMARY KEY,
    user_id    TEXT NOT NULL REFERENCES users.users (id) ON DELETE CASCADE,
    token      TEXT NOT NULL UNIQUE,
    scope      TEXT NOT NULL,
    expiry     TIMESTAMPTZ NOT NULL,
    is_revoked BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT unique_user_token_type UNIQUE (user_id, scope)
);

CREATE INDEX idx_tokens_user_id ON users.tokens (user_id);
CREATE INDEX idx_tokens_type ON users.tokens (scope);
CREATE INDEX idx_tokens_is_revoked ON users.tokens (is_revoked);

-- RBAC seed data. This was previously only present as hand-inserted rows in
-- the live database, never captured in a migration -- a full reset (drop +
-- re-migrate) wiped it with no way to recover it structurally. IDs/names
-- below are recovered from a still-live Redis permission cache for the
-- admin user rather than invented: every permission name matches a
-- PermissionMiddleware("...") call across all services' routes.go, plus
-- BUY_PRODUCTS, which isn't route-gated the same way. The buyer role's
-- grants (BUY_PRODUCTS, MANAGE_BASKETS, MANAGE_ADDRESSES) are the one
-- inferred part -- no cached evidence for a buyer-role permission set
-- existed to recover it from.
INSERT INTO users.roles (id, name) VALUES
    ('13a2f208-bfbf-4eea-b040-28a42bee08f1', 'store_admin'),
    ('8a1df9e1-d2cc-4d08-81dd-d805a56e03d3', 'store_buyer');

INSERT INTO users.permissions (id, name) VALUES
    ('e04ab3ad-610f-4f5e-a00a-84adbd5d14ad', 'BUY_PRODUCTS'),
    ('311364d8-edce-4dda-a385-3bfc4143a50b', 'MANAGE_ADDRESSES'),
    ('3f8e2a32-0955-408d-a130-c318e2c34489', 'MANAGE_BASKETS'),
    ('f3119233-1c3b-4fec-9836-45fdeeb4d34a', 'MANAGE_INVOICES'),
    ('797da2ad-1702-4e73-be98-2d75db0254ab', 'MANAGE_ORDERS'),
    ('7861c86d-b636-4976-8fb1-f8e8a8e1d46d', 'MANAGE_PAYMENTS'),
    ('9038e096-9bb5-465f-aa85-1903a6fe45da', 'MANAGE_PRODUCTS'),
    ('ba0dc689-72de-4c2f-9d3f-c7d46ef56cff', 'MANAGE_STORES'),
    ('a22067fd-2575-4bda-831a-3acf34544168', 'MANAGE_USERS');

INSERT INTO users.role_permissions (role_id, permission_id)
    SELECT '13a2f208-bfbf-4eea-b040-28a42bee08f1', id FROM users.permissions;

INSERT INTO users.role_permissions (role_id, permission_id) VALUES
    ('8a1df9e1-d2cc-4d08-81dd-d805a56e03d3', 'e04ab3ad-610f-4f5e-a00a-84adbd5d14ad'),
    ('8a1df9e1-d2cc-4d08-81dd-d805a56e03d3', '3f8e2a32-0955-408d-a130-c318e2c34489'),
    ('8a1df9e1-d2cc-4d08-81dd-d805a56e03d3', '311364d8-edce-4dda-a385-3bfc4143a50b');

-- Argon2id hash of the "admin.password" value in the shared beecore-eda
-- config (local: /Users/vrock/Public/Common/infra/Deilora/config;
-- k3d: .../k3d/config/config-k8s.json), generated with the exact scheme
-- beecore-hash-mod uses (salt:hash, base64 raw-std,
-- time=1/memory=64MB/threads=4/keyLen=32) and verified against CheckHash
-- before being committed here.
INSERT INTO users.users (id, first_name, last_name, email, password, enabled) VALUES
    ('6c21a2ef-c47b-4104-b619-72d9677a9887', 'Marco', 'Almeida', 'malmeidap@hotmail.com',
     'YZQNm0DIEa7IDpktAoSIUw:Mw1PqYSiwnmk8z+oRQVq2FAFRi3vb1x3v0L+JBwZLgs', TRUE);

INSERT INTO users.user_roles (user_id, role_id) VALUES
    ('6c21a2ef-c47b-4104-b619-72d9677a9887', '13a2f208-bfbf-4eea-b040-28a42bee08f1');