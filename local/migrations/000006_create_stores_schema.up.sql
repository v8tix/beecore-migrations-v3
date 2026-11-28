-- unaccent, pg_trgm, and vector are trusted extensions (installable
-- without superuser). unaccent strips diacritics spanish_stem doesn't fold
-- on its own: a/e/i/o/u strip either way via spanish_stem, but ene (n with
-- a tilde) is a distinct base letter to it, not an accented vowel -- so
-- "ninos" alone never matches a product named with "ninos" (with the
-- tilde) under plain 'spanish'. Chaining unaccent before spanish_stem in a
-- custom config fixes that both ways. See README "Full-Text Search
-- Configuration" and "Hybrid Product Search".
CREATE EXTENSION IF NOT EXISTS unaccent;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS vector;

-- The default pg_trgm.word_similarity_threshold (0.6) is too strict for
-- realistic short-brand-name typo tolerance: word_similarity('uniclo',
-- 'uniqlo') = 0.43, a single-letter swap in a 6-letter word, scores below
-- it -- confirmed directly while building beecore-stores' trigram search.
-- Lowering it to 0.3 is a database-level default (ALTER DATABASE), not a
-- per-query SET: the GIN index only accelerates the <% operator (which
-- reads this GUC), not a raw word_similarity(...) > threshold comparison,
-- and a per-query session-level SET would leak across pooled connections.
-- A DO block with dynamic SQL targets whatever database this migration
-- runs against (local/k3d/prod all have different database names), rather
-- than hardcoding one.
DO $$
BEGIN
    EXECUTE format('ALTER DATABASE %I SET pg_trgm.word_similarity_threshold = 0.3', current_database());
END
$$;

CREATE TEXT SEARCH CONFIGURATION public.spanish_unaccent (COPY = spanish);

ALTER TEXT SEARCH CONFIGURATION public.spanish_unaccent
    ALTER MAPPING FOR hword, hword_part, word
    WITH unaccent, spanish_stem;

CREATE TABLE stores.stores
(
    id            TEXT NOT NULL,
    name          TEXT NOT NULL,
    participating BOOLEAN NOT NULL DEFAULT FALSE,
    user_id       TEXT,
    address_id    TEXT,
    img_url       TEXT,
    website       TEXT,
    description   TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (id)
);

CREATE INDEX participating_stores_idx ON stores.stores (participating) WHERE participating;
CREATE INDEX stores_user_id_idx ON stores.stores (user_id);

CREATE TABLE stores.products
(
    id                   TEXT NOT NULL,
    store_id             TEXT NOT NULL,
    name                 TEXT NOT NULL,
    description          TEXT NOT NULL,
    sku                  TEXT NOT NULL,
    price                DECIMAL(9,2) NOT NULL,
    category             TEXT,
    img_url              TEXT,
    video_url            TEXT,
    status               TEXT,
    quantity             INT,
    weight               DECIMAL(9,2),
    width                DECIMAL(9,2),
    height               DECIMAL(9,2),
    depth                DECIMAL(9,2),
    discount_percentage  INT,
    discount_description TEXT,
    subtotal             DECIMAL(9,2),
    created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    -- Single combined tsvector: name weighted 'A' (1.0), description weighted 'B'
    -- (0.4) via setweight, per Postgres's standard full-text ranking pattern.
    -- One GIN index instead of two — cheaper to maintain, same relative
    -- name-outranks-description ordering as the previous two-column design.
    -- Built against spanish_unaccent (see extensions block above), not plain
    -- 'spanish', so stress accents AND ene-with-tilde both fold.
    lexemes              TSVECTOR GENERATED ALWAYS AS (
                             setweight(to_tsvector('spanish_unaccent', COALESCE(name, '')), 'A') ||
                             setweight(to_tsvector('spanish_unaccent', COALESCE(description, '')), 'B')
                         ) STORED,
    -- Semantic embedding (OpenAI text-embedding-3-small, 1536 dims).
    -- Nullable: populated asynchronously after insert, not at write time --
    -- see README "Hybrid Product Search". A product is searchable via
    -- lexemes/trigram immediately; semantic ranking kicks in once this
    -- backfills.
    embedding            VECTOR(1536),
    PRIMARY KEY (id)
);

CREATE INDEX store_products_idx ON stores.products (store_id);
CREATE INDEX idx_products_store_id_updated_at ON stores.products (store_id, updated_at DESC);
CREATE INDEX idx_stores_products_lexemes ON stores.products USING GIN (lexemes);
-- Trigram similarity: catches stopword collisions (e.g. "uno" is a Spanish
-- stopword lexemes discards entirely) and typos that lexemes/tsquery can't,
-- since trigram matching never consults a dictionary.
CREATE INDEX idx_stores_products_name_trgm ON stores.products USING GIN (name gin_trgm_ops);
CREATE INDEX idx_stores_products_description_trgm ON stores.products USING GIN (description gin_trgm_ops);
-- cosine distance: OpenAI embeddings are normalized, so cosine is the
-- standard/recommended distance for them (vs. L2 or inner product).
CREATE INDEX idx_stores_products_embedding_hnsw ON stores.products USING hnsw (embedding vector_cosine_ops);

CREATE TABLE stores.events
(
    stream_id      TEXT        NOT NULL,
    stream_name    TEXT        NOT NULL,
    stream_version INT         NOT NULL,
    event_id       TEXT        NOT NULL,
    event_name     TEXT        NOT NULL,
    event_version  INT         NOT NULL DEFAULT 1,
    event_data     BYTEA       NOT NULL,
    occurred_at    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    causation_id   TEXT        NOT NULL,
    correlation_id TEXT        NOT NULL,
    caused_by      TEXT,
    PRIMARY KEY (stream_id, stream_name, stream_version)
);

CREATE INDEX idx_events_stream_version_event_name ON stores.events (stream_version, event_name);
CREATE INDEX idx_events_event_name_stream_id ON stores.events (event_name, stream_id);
CREATE INDEX idx_events_event_data_jsonb ON stores.events USING GIN (bytea_to_jsonb_utf8(event_data));
CREATE INDEX idx_events_causation_id ON stores.events (causation_id);
CREATE INDEX idx_events_correlation_id ON stores.events (correlation_id);
CREATE INDEX idx_events_caused_by ON stores.events (caused_by);

CREATE TABLE stores.inbox
(
    id          TEXT NOT NULL,
    name        TEXT NOT NULL,
    subject     TEXT NOT NULL,
    data        BYTEA NOT NULL,
    received_at TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (id)
);

CREATE TABLE stores.outbox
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

CREATE INDEX stores_unpublished_idx ON stores.outbox (published_at) WHERE published_at IS NULL;
CREATE INDEX stores_partition_unpublished_idx ON stores.outbox (id_hash, id) WHERE published_at IS NULL;
CREATE INDEX stores_failed_idx ON stores.outbox (aggregate_id) WHERE failed = TRUE;