#!/usr/bin/env bash

# k3d equivalent of local/scripts/local/seed_db.sh — same seed data, executed
# via `kubectl exec` (the pod's own psql) instead of `docker exec` against a
# docker-compose container that doesn't exist in k3d.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"

source "${PROJECT_ROOT}/local/k3d.env"

PSQL_CMD=(kubectl --context "${K3D_CONTEXT}" -n "${K3D_NAMESPACE}" exec "deploy/${K3D_DEPLOYMENT}" -- \
  psql -U "${LOCAL_DB_USER}" -d "${LOCAL_DB}")

echo "Starting seed data insertion (k3d: ${K3D_CONTEXT}/${K3D_NAMESPACE})..."

# 1. Insert admin user
#
# Password is an Argon2id hash of the "admin.password" value in the shared
# beecore-eda config (local: /Users/vrock/Public/Common/infra/Deilora/config;
# k3d: .../k3d/config/config-k8s.json), generated with the exact scheme
# beecore-hash-mod uses (salt:hash, base64 raw-std,
# time=1/memory=64MB/threads=4/keyLen=32) and verified against CheckHash
# before being committed here.
echo "1. Inserting admin user..."
"${PSQL_CMD[@]}" -c "
INSERT INTO users.users (id,
                         dni,
                         first_name,
                         last_name,
                         email,
                         birthday,
                         genre,
                         phone,
                         img_url,
                         website,
                         enabled,
                         password)
VALUES ('6c21a2ef-c47b-4104-b619-72d9677a9887',
        '1718725938',
        'Marco',
        'Almeida',
        'malmeidap@hotmail.com',
        '12-04-1983',
        'male',
        '0987837393',
        'www.google.com',
        'www.google.com',
        true,
        'YZQNm0DIEa7IDpktAoSIUw:Mw1PqYSiwnmk8z+oRQVq2FAFRi3vb1x3v0L+JBwZLgs')
RETURNING id;
"

# 2. Insert roles/permissions/role_permissions (RBAC seed data)
#
# IDs/names are recovered from a still-live Redis permission cache for the
# admin user rather than invented: every permission name matches a
# PermissionMiddleware("...") call across all services' routes.go, plus
# BUY_PRODUCTS, which isn't route-gated the same way. The buyer role's
# grants (BUY_PRODUCTS, MANAGE_BASKETS, MANAGE_ADDRESSES) are the one
# inferred part -- no cached evidence for a buyer-role permission set
# existed to recover it from.
echo "2. Inserting roles..."
"${PSQL_CMD[@]}" -c "
INSERT INTO users.roles (id, name) VALUES
    ('13a2f208-bfbf-4eea-b040-28a42bee08f1', 'STORE_ADMIN'),
    ('8a1df9e1-d2cc-4d08-81dd-d805a56e03d3', 'STORE_BUYER');
"

echo "3. Inserting permissions..."
"${PSQL_CMD[@]}" -c "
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
"

echo "4. Inserting admin roles..."
"${PSQL_CMD[@]}" -c "
INSERT INTO users.user_roles (user_id, role_id) VALUES
    ('6c21a2ef-c47b-4104-b619-72d9677a9887', '13a2f208-bfbf-4eea-b040-28a42bee08f1');
"

echo "5. Inserting role permissions..."
"${PSQL_CMD[@]}" -c "
INSERT INTO users.role_permissions (role_id, permission_id)
    SELECT '13a2f208-bfbf-4eea-b040-28a42bee08f1', id FROM users.permissions;

INSERT INTO users.role_permissions (role_id, permission_id) VALUES
    ('8a1df9e1-d2cc-4d08-81dd-d805a56e03d3', 'e04ab3ad-610f-4f5e-a00a-84adbd5d14ad'),
    ('8a1df9e1-d2cc-4d08-81dd-d805a56e03d3', '3f8e2a32-0955-408d-a130-c318e2c34489'),
    ('8a1df9e1-d2cc-4d08-81dd-d805a56e03d3', '311364d8-edce-4dda-a385-3bfc4143a50b');
"

# 6. Insert taxonomies (filtered production category set, see local/seed-data/taxonomy_production_seed.sql)
echo "6. Inserting taxonomies..."
kubectl --context "${K3D_CONTEXT}" -n "${K3D_NAMESPACE}" exec -i "deploy/${K3D_DEPLOYMENT}" -- \
  psql -U "${LOCAL_DB_USER}" -d "${LOCAL_DB}" < "${PROJECT_ROOT}/local/seed-data/taxonomy_production_seed.sql"

echo ""
echo "Seed data inserted successfully!"
echo ""
echo "Admin user credentials:"
echo "  Email: malmeidap@hotmail.com"
echo "  Password: (hashed)"
echo ""
echo "Roles created:"
echo "  - STORE_ADMIN"
echo "  - STORE_BUYER"
echo ""
echo "Permissions created: 9 total"
echo ""
echo "Taxonomy categories created: 1099 (filtered production category set)"
