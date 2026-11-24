-- unaccent is a trusted extension (installable without superuser) that
-- strips diacritics, including ones spanish_stem doesn't fold on its own:
-- a/e/i/o/u strip either way, but ene (n with a tilde) is a distinct base
-- letter to spanish_stem, not an accented vowel, so "ninos" alone never
-- matched a product named with "ninos" (with the tilde). Chaining unaccent
-- before spanish_stem in a custom config fixes that for both directions.
-- See README "Full-Text Search Configuration".
CREATE EXTENSION IF NOT EXISTS unaccent;

CREATE TEXT SEARCH CONFIGURATION public.spanish_unaccent (COPY = spanish);

ALTER TEXT SEARCH CONFIGURATION public.spanish_unaccent
    ALTER MAPPING FOR hword, hword_part, word
    WITH unaccent, spanish_stem;

-- Generated columns can't be ALTERed in place, so rebuild it against the new
-- config. Dropping it also drops the dependent GIN index; STORED means the
-- column recomputes for every existing row as part of the ADD COLUMN.
DROP INDEX IF EXISTS stores.idx_stores_products_lexemes;
ALTER TABLE stores.products DROP COLUMN lexemes;

ALTER TABLE stores.products ADD COLUMN lexemes TSVECTOR GENERATED ALWAYS AS (
                                 setweight(to_tsvector('spanish_unaccent', COALESCE(name, '')), 'A') ||
                                 setweight(to_tsvector('spanish_unaccent', COALESCE(description, '')), 'B')
                             ) STORED;

CREATE INDEX idx_stores_products_lexemes ON stores.products USING GIN (lexemes);
