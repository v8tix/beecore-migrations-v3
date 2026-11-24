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
