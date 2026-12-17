-- WaveCast S12 workshop: queries that turn the ADR assumptions into measurements.
-- Run in psql, AFTER schema.sql, seed.sql, index.sql. Paste the results into ADR-1.
SET search_path TO final, public;

-- ---------------------------------------------------------------
-- M1. Skew: how many followers does the top creator really have?
--     (ADR says ~13k for creator 1; replace with the real number)
-- ---------------------------------------------------------------
SELECT creator_id, count(*) AS followers
FROM follows GROUP BY creator_id ORDER BY followers DESC LIMIT 5;

-- ---------------------------------------------------------------
-- M2. Option A cost: count(*) per creator, WITH and WITHOUT the index.
--     DROP INDEX is transactional, so we roll it back afterwards.
-- ---------------------------------------------------------------
-- A-after (index follows_creator_listener_idx present)
EXPLAIN (ANALYZE, BUFFERS) SELECT count(*) FROM follows WHERE creator_id = 1;

-- A-before (index dropped inside a transaction)
SELECT schemaname, indexname, indexdef
FROM pg_indexes
WHERE schemaname IN ('final', 'public')
  AND tablename = 'follows';

BEGIN;
DROP INDEX IF EXISTS follows_creator_listener_idx;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM follows WHERE creator_id = 1;
ROLLBACK;

-- ---------------------------------------------------------------
-- M3. Option B read cost: primary-key lookup of the stored counter.
-- ---------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS) SELECT follower_count FROM creators WHERE id = 1;

-- ---------------------------------------------------------------
-- M4. Cost of the critical write (one follow), rolled back afterwards.
--     Picks a listener that does not follow creator 1 yet.
-- ---------------------------------------------------------------
SELECT l.id AS listener_id
FROM listeners l
WHERE NOT EXISTS (SELECT 1 FROM follows f WHERE f.listener_id = l.id AND f.creator_id = 1)
LIMIT 1 --\gset
--\set creator_id 1

ROLLBACK;

BEGIN;
EXPLAIN (ANALYZE, BUFFERS)
WITH ins AS (
    INSERT INTO follows (listener_id, creator_id)
    VALUES (5, 1)
    ON CONFLICT DO NOTHING
    RETURNING creator_id
)
UPDATE creators c
SET follower_count = c.follower_count + 1
FROM ins
WHERE c.id = ins.creator_id;
ROLLBACK;

--listener_id that didn't follow creator 1
SELECT l.id AS listener_id
FROM listeners l
WHERE NOT EXISTS (
    SELECT 1 FROM follows f WHERE f.listener_id = l.id AND f.creator_id = 1
)
LIMIT 1;

-- ---------------------------------------------------------------
-- M5. Drift check: stored counter vs real count. Expect ZERO rows.
--     Run as a privileged role (RLS would hide follows from app_user).
-- ---------------------------------------------------------------
SELECT c.id, c.follower_count, f.n AS real_count
FROM creators c
LEFT JOIN (SELECT creator_id, count(*) AS n FROM follows GROUP BY creator_id) f ON f.creator_id = c.id
WHERE c.follower_count <> coalesce(f.n, 0);

-- ---------------------------------------------------------------
-- M6. Row-level security: does count(*) go wrong for app_user?
--     If RLS filters follows by listener, expect 0 or 1, not thousands.
-- ---------------------------------------------------------------
ROLLBACK;

BEGIN;
SET LOCAL ROLE app_user;
SET LOCAL wavecast.listener_id = '1';

SELECT
    (SELECT count(*) FROM final.follows WHERE creator_id = 1) AS count_seen_by_app_user,
    (SELECT follower_count FROM final.creators WHERE id = 1) AS stored_counter_seen_by_app_user;
ROLLBACK;

-- Can app_user UPDATE creators directly? (Downside 3 in the ADR.) Expect "permission denied" if locked down.
BEGIN;
SET LOCAL ROLE app_user;
UPDATE final.creators SET follower_count = 999999 WHERE id = 1;
ROLLBACK;

-- ---------------------------------------------------------------
-- M7. Size assumption: is a play_events row really ~200 bytes with indexes?
--     (Step 1 uses 200 B x 2 for indexes; the seed has ~800k rows.)
-- ---------------------------------------------------------------
SELECT count(*) AS rows,
       pg_size_pretty(sum(pg_total_relation_size(c.oid))) AS total_size,
       round(sum(pg_total_relation_size(c.oid))::numeric / NULLIF((SELECT count(*) FROM play_events), 0)) AS bytes_per_row_incl_indexes
FROM pg_class c
JOIN pg_inherits i ON i.inhrelid = c.oid
WHERE i.inhparent = 'final.play_events'::regclass;

-- ---------------------------------------------------------------
-- M8. After the pgbench run: were the counter updates HOT, and how much bloat?
-- ---------------------------------------------------------------
SELECT relname, n_tup_upd, n_tup_hot_upd, n_dead_tup
FROM pg_stat_user_tables WHERE schemaname = 'final' AND relname IN ('creators', 'follows');

-- ---------------------------------------------------------------
-- M9. Partitions: which months exist, and create the missing ones.
-- ---------------------------------------------------------------
SELECT c.relname, pg_get_expr(c.relpartbound, c.oid) AS bounds
FROM pg_inherits i JOIN pg_class c ON c.oid = i.inhrelid
WHERE i.inhparent = 'final.play_events'::regclass ORDER BY c.relname;

CREATE TABLE IF NOT EXISTS play_events_2027_02 PARTITION OF play_events FOR VALUES FROM ('2027-02-01') TO ('2027-03-01');
CREATE TABLE IF NOT EXISTS play_events_2027_03 PARTITION OF play_events FOR VALUES FROM ('2027-03-01') TO ('2027-04-01');
CREATE TABLE IF NOT EXISTS play_events_default PARTITION OF play_events DEFAULT;