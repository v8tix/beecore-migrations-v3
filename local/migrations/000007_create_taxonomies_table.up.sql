CREATE TABLE stores.taxonomies
(
    id         TEXT NOT NULL,
    name       TEXT NOT NULL,
    parent_id  TEXT REFERENCES stores.taxonomies (id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (id)
);

CREATE UNIQUE INDEX taxonomies_sibling_name_idx ON stores.taxonomies (COALESCE(parent_id, ''), lower(name));
CREATE INDEX taxonomies_parent_id_idx ON stores.taxonomies (parent_id);

-- NOT NULL backstops a rule the application already enforces:
-- AddProduct/UpdateProduct reject an empty categoryID via
-- validateProductCategory's taxonomy lookup, but nothing stopped a NULL
-- from reaching the table any other way (a raw insert, a bad backfill) --
-- confirmed reachable while debugging a product search crash caused by
-- exactly that.
ALTER TABLE stores.products ADD COLUMN category_id TEXT NOT NULL REFERENCES stores.taxonomies (id);
ALTER TABLE stores.products ADD COLUMN category_name TEXT NOT NULL;
