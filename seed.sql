-- WaveCast seed data (D3). Run AFTER schema.sql. Deterministic (setseed).
-- Volumes: 20k listeners, 300 creators, 3k content, ~150k follows,
--          5k playlists, 100k sessions, ~800k play_events over the last 42 days.
-- Skew: "random()^2" makes low ids much more popular than high ids (a few hits, long tail).

SET search_path TO final, public;

SELECT setseed(0.42);

INSERT INTO countries VALUES
 ('TH','Thailand'),('SG','Singapore'),('ES','Spain'),('US','United States'),
 ('GB','United Kingdom'),('DE','Germany'),('JP','Japan'),('BR','Brazil');

INSERT INTO creators (name, country_code, created_at)
SELECT 'Creator ' || g,
       (ARRAY['TH','SG','ES','US','GB','DE','JP','BR'])[1 + floor(random()*8)::int],
       now() - (200 + random()*600) * interval '1 day'
FROM generate_series(1, 300) g;

-- 2/3 episodes, 1/3 songs. Episodes 10-90 min, songs 2-6 min.
INSERT INTO content (creator_id, kind, title, duration_sec, published_at)
SELECT 1 + floor(300 * random()^1.5)::int,
       k,
       initcap(k) || ' #' || g,
       CASE WHEN k = 'episode' THEN 600 + floor(random()*4800)::int
            ELSE 120 + floor(random()*240)::int END,
       now() - random() * 300 * interval '1 day'
FROM (SELECT g, CASE WHEN g % 3 = 0 THEN 'song' ELSE 'episode' END AS k
      FROM generate_series(1, 3000) g) s;

INSERT INTO listeners (display_name, email, country_code, created_at)
SELECT 'Listener ' || g,
       'listener' || g || '@example.com',
       (ARRAY['TH','TH','TH','SG','ES','US','US','GB','DE','JP','BR'])[1 + floor(random()*11)::int],
       now() - (60 + random()*500) * interval '1 day'
FROM generate_series(1, 20000) g;

-- Follows: popular creators (low ids) attract far more followers.
INSERT INTO follows (listener_id, creator_id, followed_at)
SELECT 1 + floor(20000 * random())::int,
       1 + floor(300 * random()^3)::int,
       now() - random() * 60 * interval '1 day'
FROM generate_series(1, 150000)
ON CONFLICT DO NOTHING;

-- Bring the denormalised counter in line with reality.
UPDATE creators c SET follower_count = f.n
FROM (SELECT creator_id, count(*) AS n FROM follows GROUP BY creator_id) f
WHERE c.id = f.creator_id;

INSERT INTO playlists (listener_id, name)
SELECT g, 'Playlist ' || n
FROM generate_series(1, 4000) g, generate_series(1, 2) n
WHERE g % 2 = 0 OR n = 1;

-- ~10 items per playlist; popular content shows up more often.
INSERT INTO playlist_items (playlist_id, content_id, position)
SELECT playlist_id, content_id, row_number() OVER (PARTITION BY playlist_id ORDER BY content_id)
FROM (SELECT DISTINCT p.id AS playlist_id, 1 + floor(3000 * random()^2)::int AS content_id
      FROM playlists p, generate_series(1, 10)) x;

-- Sessions: spread over the last 42 days, 5-60 minutes each.
INSERT INTO sessions (listener_id, device_type, started_at, ended_at)
SELECT listener_id, device_type, s, s + dur * interval '1 minute'
FROM (SELECT 1 + floor(20000 * random())::int AS listener_id,
             (ARRAY['phone','phone','phone','desktop','desktop','tablet','smart_speaker','car'])[1 + floor(random()*8)::int] AS device_type,
             now() - interval '1 hour' - random() * 42 * interval '1 day' AS s,   -- ends before now()
             5 + random()*55 AS dur
      FROM generate_series(1, 100000)) t;

-- Play events: 1-9 plays per session (~800k rows), inside the session window.
-- seconds_played: ~40% listened to the end, the rest stopped part-way.
WITH sn AS MATERIALIZED (
    -- number of plays per session, drawn once PER SESSION
    SELECT s.id, s.listener_id, s.started_at, s.ended_at,
           1 + floor(random()*9)::int AS n
    FROM sessions s
), ev AS MATERIALIZED (
    -- one row per play; every random value is drawn per play row
    -- (BUG FIXED: a random() in a subquery that does not reference the outer row
    --  is evaluated once, which made every session play the same 8 items)
    SELECT sn.id AS session_id, sn.listener_id, sn.started_at, sn.ended_at,
           1 + floor(3000 * random()^2)::int AS cid,
           random() AS r_time, random() AS r_part, random() AS r_full
    FROM sn CROSS JOIN LATERAL generate_series(1, sn.n)
)
INSERT INTO play_events (listener_id, content_id, session_id, started_at, seconds_played)
SELECT ev.listener_id, c.id, ev.session_id,
       ev.started_at + ev.r_time * (ev.ended_at - ev.started_at),
       CASE WHEN ev.r_full < 0.4 THEN c.duration_sec
            ELSE floor(c.duration_sec * ev.r_part)::int END
FROM ev JOIN content c ON c.id = ev.cid;

ANALYZE;