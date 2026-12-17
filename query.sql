-- WaveCast: the 8 questions of D1 (D3). Run after schema.sql, seed.sql, indexes.sql.
-- Parameters used below: listener 9574, song 3, creator X = 1.

SET search_path TO final, public;

------------------------------------------------------------------------
-- Q1. A listener's recently played (last 20 plays)
------------------------------------------------------------------------
SELECT pe.started_at, c.kind, c.title, cr.name AS creator, pe.seconds_played
FROM play_events pe
JOIN content  c  ON c.id  = pe.content_id
JOIN creators cr ON cr.id = c.creator_id
WHERE pe.listener_id = 9574
ORDER BY pe.started_at DESC
LIMIT 20;

------------------------------------------------------------------------
-- Q2. Top 20 episodes this week (last 7 days) per country of the listener
--     (ranked by number of plays; ties broken by content id so it is stable)
------------------------------------------------------------------------
SELECT country_code, rank, content_id, title, plays
FROM (
    SELECT l.country_code, c.id AS content_id, c.title, count(*) AS plays,
           row_number() OVER (PARTITION BY l.country_code
                              ORDER BY count(*) DESC, c.id) AS rank
    FROM play_events pe
    JOIN listeners l ON l.id = pe.listener_id
    JOIN content   c ON c.id = pe.content_id AND c.kind = 'episode'
    WHERE pe.started_at >= now() - interval '7 days'
    GROUP BY l.country_code, c.id, c.title
) ranked
WHERE rank <= 20
ORDER BY country_code, rank;

------------------------------------------------------------------------
-- Q3. Total listening minutes per creator per month
------------------------------------------------------------------------
SELECT cr.id AS creator_id, cr.name,
       date_trunc('month', pe.started_at)::date AS month,
       round(sum(pe.seconds_played) / 60.0, 1)  AS listening_minutes
FROM play_events pe
JOIN content  c  ON c.id  = pe.content_id
JOIN creators cr ON cr.id = c.creator_id
GROUP BY cr.id, cr.name, date_trunc('month', pe.started_at)
ORDER BY month, listening_minutes DESC
LIMIT 30;   -- remove LIMIT for the full table

------------------------------------------------------------------------
-- Q4. Listeners who finish fewer than 30% of the episodes they start
--     "finished" = best play of that episode reached >= 95% of its duration.
--     Only listeners with >= 5 distinct episodes (otherwise 1 of 2 is noise).
------------------------------------------------------------------------
WITH per_episode AS (
    SELECT pe.listener_id, pe.content_id,
           max(pe.seconds_played) >= 0.95 * c.duration_sec AS finished
    FROM play_events pe
    JOIN content c ON c.id = pe.content_id AND c.kind = 'episode'
    GROUP BY pe.listener_id, pe.content_id, c.duration_sec
)
SELECT listener_id,
       count(*)                                         AS episodes_started,
       count(*) FILTER (WHERE finished)                 AS episodes_finished,
       round(100.0 * count(*) FILTER (WHERE finished) / count(*), 1) AS finish_pct
FROM per_episode
GROUP BY listener_id
HAVING count(*) >= 5
   AND count(*) FILTER (WHERE finished) < 0.30 * count(*)
ORDER BY finish_pct, episodes_started DESC
LIMIT 30;

------------------------------------------------------------------------
-- Q5. Playlists containing a given song (song 3)
------------------------------------------------------------------------
SELECT p.id AS playlist_id, p.name, p.listener_id
FROM playlist_items pi
JOIN playlists p ON p.id = pi.playlist_id
WHERE pi.content_id = 3
ORDER BY p.id
LIMIT 30;

------------------------------------------------------------------------
-- Q6. Creators followed by people who follow creator X (X = 1),
--     ordered by how many of X's followers follow them ("also follow").
------------------------------------------------------------------------
SELECT cr.id, cr.name, count(*) AS shared_followers
FROM follows fx
JOIN follows f2    ON f2.listener_id = fx.listener_id AND f2.creator_id <> fx.creator_id
JOIN creators cr   ON cr.id = f2.creator_id
WHERE fx.creator_id = 1
GROUP BY cr.id, cr.name
ORDER BY shared_followers DESC, cr.id
LIMIT 10;

------------------------------------------------------------------------
-- Q7. Average session length by device (minutes)
------------------------------------------------------------------------
SELECT device_type,
       count(*) AS sessions,
       round(avg(extract(epoch FROM ended_at - started_at)) / 60, 1) AS avg_minutes
FROM sessions
GROUP BY device_type
ORDER BY avg_minutes DESC;

------------------------------------------------------------------------
-- Q8. New followers per creator per day (last 7 days)
------------------------------------------------------------------------
SELECT creator_id, followed_at::date AS day, count(*) AS new_followers
FROM follows
WHERE followed_at >= now() - interval '7 days'
GROUP BY creator_id, followed_at::date
ORDER BY day DESC, new_followers DESC
LIMIT 30;