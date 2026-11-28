DROP INDEX IF EXISTS stores.stores_failed_idx;
DROP INDEX IF EXISTS stores.stores_partition_unpublished_idx;
DROP INDEX IF EXISTS stores.stores_unpublished_idx;
DROP TABLE IF EXISTS stores.outbox;
DROP TABLE IF EXISTS stores.inbox;
DROP INDEX IF EXISTS stores.idx_events_caused_by;
DROP INDEX IF EXISTS stores.idx_events_correlation_id;
DROP INDEX IF EXISTS stores.idx_events_causation_id;
DROP INDEX IF EXISTS stores.idx_events_event_data_jsonb;
DROP INDEX IF EXISTS stores.idx_events_event_name_stream_id;
DROP INDEX IF EXISTS stores.idx_events_stream_version_event_name;
DROP TABLE IF EXISTS stores.events;
DROP INDEX IF EXISTS stores.idx_stores_products_embedding_hnsw;
DROP INDEX IF EXISTS stores.idx_stores_products_description_trgm;
DROP INDEX IF EXISTS stores.idx_stores_products_name_trgm;
DROP INDEX IF EXISTS stores.idx_stores_products_lexemes;
DROP INDEX IF EXISTS stores.idx_products_store_id_updated_at;
DROP INDEX IF EXISTS stores.store_products_idx;
DROP TABLE IF EXISTS stores.products;
DROP INDEX IF EXISTS stores.stores_user_id_idx;
DROP INDEX IF EXISTS stores.participating_stores_idx;
DROP TABLE IF EXISTS stores.stores;

DROP TEXT SEARCH CONFIGURATION IF EXISTS public.spanish_unaccent;

DO $$
BEGIN
    EXECUTE format('ALTER DATABASE %I RESET pg_trgm.word_similarity_threshold', current_database());
END
$$;

DROP EXTENSION IF EXISTS vector;
DROP EXTENSION IF EXISTS pg_trgm;
DROP EXTENSION IF EXISTS unaccent;