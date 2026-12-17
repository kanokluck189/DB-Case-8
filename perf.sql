SET search_path TO final, public;

-- EXPLAIN ANALYZE for the 2 most important queries (Q1 and Q2).
-- Each is run twice; read the SECOND run (warm cache).
--\echo '=== Q1 recently played (run 1, warm-up) ==='
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF, TIMING OFF)
SELECT pe.started_at, c.title, pe.seconds_played
FROM play_events pe JOIN content c ON c.id = pe.content_id
WHERE pe.listener_id = 9574 ORDER BY pe.started_at DESC LIMIT 20;
--\echo '=== Q1 recently played (run 2) ==='
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT pe.started_at, c.title, pe.seconds_played
FROM play_events pe JOIN content c ON c.id = pe.content_id
WHERE pe.listener_id = 9574 ORDER BY pe.started_at DESC LIMIT 20;

--\echo '=== Q2 top episodes per country, last 7 days (run 1, warm-up) ==='
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF, TIMING OFF)
SELECT l.country_code, c.id, count(*) FROM play_events pe
JOIN listeners l ON l.id = pe.listener_id
JOIN content c ON c.id = pe.content_id AND c.kind = 'episode'
WHERE pe.started_at >= now() - interval '7 days' GROUP BY l.country_code, c.id;
--\echo '=== Q2 (run 2) ==='
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT l.country_code, c.id, count(*) FROM play_events pe
JOIN listeners l ON l.id = pe.listener_id
JOIN content c ON c.id = pe.content_id AND c.kind = 'episode'
WHERE pe.started_at >= now() - interval '7 days' GROUP BY l.country_code, c.id;