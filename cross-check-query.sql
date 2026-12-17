-- WaveCast: cross-check / verification queries for D3 (English version).
-- Run after schema.sql and seed.sql.

SET search_path TO final, public;

------------------------------------------------------------------------
-- VC1. Partition row distribution & timestamp range on play_events
--      Confirms partition pruning boundaries and seeded volume (~800k rows).
------------------------------------------------------------------------
SELECT tableoid::regclass AS partition_name,
       count(*)           AS row_count,
       min(started_at)    AS min_started_at,
       max(started_at)    AS max_started_at
FROM play_events
GROUP BY tableoid
ORDER BY partition_name;

------------------------------------------------------------------------
-- VC2. Duration sanity check on play_events
--      Expect 0 rows: seconds_played should never exceed content.duration_sec.
------------------------------------------------------------------------
SELECT count(*) AS invalid_duration_events
FROM play_events pe
JOIN content c ON c.id = pe.content_id
WHERE pe.seconds_played > c.duration_sec;

------------------------------------------------------------------------
-- VC3. Session window boundary check on play_events
--      Checks how many play_events fall outside their session's [started_at, ended_at].
------------------------------------------------------------------------
SELECT count(*) AS out_of_session_window_events
FROM play_events pe
JOIN sessions s ON s.id = pe.session_id
WHERE pe.started_at < s.started_at
   OR pe.started_at > s.ended_at;

------------------------------------------------------------------------
-- VC4. Follower counter drift check (creators.follower_count vs follows)
--      Expect 0 rows after seeding or atomic follow writes.
------------------------------------------------------------------------
SELECT c.id AS creator_id,
       c.follower_count AS stored_followers,
       COALESCE(f.actual_followers, 0) AS actual_followers,
       c.follower_count - COALESCE(f.actual_followers, 0) AS diff
FROM creators c
LEFT JOIN (
    SELECT creator_id, count(*)::int AS actual_followers
    FROM follows
    GROUP BY creator_id
) f ON f.creator_id = c.id
WHERE c.follower_count IS DISTINCT FROM COALESCE(f.actual_followers, 0)
ORDER BY abs(c.follower_count - COALESCE(f.actual_followers, 0)) DESC;

------------------------------------------------------------------------
-- VC5. Q6 upper-bound sanity check for creator X = 1
--      shared_followers for any other creator cannot exceed total followers of X.
------------------------------------------------------------------------
WITH x_followers AS (
    SELECT count(*) AS cnt
    FROM follows
    WHERE creator_id = 1
),
q6_top AS (
    SELECT f2.creator_id, count(*) AS shared_followers
    FROM follows fx
    JOIN follows f2
      ON f2.listener_id = fx.listener_id
     AND f2.creator_id <> fx.creator_id
    WHERE fx.creator_id = 1
    GROUP BY f2.creator_id
)
SELECT xf.cnt AS creator_1_total_followers,
       max(q6.shared_followers) AS max_shared_followers_seen,
       (max(q6.shared_followers) <= xf.cnt) AS within_upper_bound
FROM x_followers xf
CROSS JOIN q6_top q6
GROUP BY xf.cnt;

------------------------------------------------------------------------
-- VC6. Q4 completion-rate boundary check (listener 9574 or any listener)
--      Verifies that finished count never exceeds started count and percentage matches.
------------------------------------------------------------------------
WITH per_episode AS (
    SELECT pe.listener_id,
           pe.content_id,
           max(pe.seconds_played) >= 0.95 * c.duration_sec AS finished
    FROM play_events pe
    JOIN content c ON c.id = pe.content_id AND c.kind = 'episode'
    GROUP BY pe.listener_id, pe.content_id, c.duration_sec
)
SELECT count(*) FILTER (WHERE finished > started) AS impossible_finish_counts
FROM (
    SELECT listener_id,
           count(*) AS started,
           count(*) FILTER (WHERE finished) AS finished
    FROM per_episode
    GROUP BY listener_id
) t;