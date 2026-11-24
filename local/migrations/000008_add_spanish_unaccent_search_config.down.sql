DROP INDEX IF EXISTS stores.idx_stores_products_lexemes;
ALTER TABLE stores.products DROP COLUMN lexemes;

ALTER TABLE stores.products ADD COLUMN lexemes TSVECTOR GENERATED ALWAYS AS (
                                 setweight(to_tsvector('spanish', COALESCE(name, '')), 'A') ||
                                 setweight(to_tsvector('spanish', COALESCE(description, '')), 'B')
                             ) STORED;

CREATE INDEX idx_stores_products_lexemes ON stores.products USING GIN (lexemes);

DROP TEXT SEARCH CONFIGURATION IF EXISTS public.spanish_unaccent;
DROP EXTENSION IF EXISTS unaccent;
