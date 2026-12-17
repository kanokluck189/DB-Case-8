-- Secondary indexes chosen for the real queries (D3 performance).
-- schema.sql has only PK/UNIQUE indexes, so "before" = without this file.

SET search_path TO final, public;

-- Q1 recently played: one listener's plays, newest first (index gives the order -> no sort).
CREATE INDEX IF NOT EXISTS play_events_listener_time_idx
    ON play_events (listener_id, started_at DESC);

-- Q2 top episodes this week: range on started_at, and the covering columns
-- let Postgres answer from the index alone (index-only scan).
CREATE INDEX IF NOT EXISTS play_events_time_cov_idx
    ON play_events (started_at) INCLUDE (content_id, listener_id);

-- Q6 creators followed by X's followers: look up by creator, return listener.
CREATE INDEX IF NOT EXISTS follows_creator_listener_idx
    ON follows (creator_id, listener_id);

-- Q5 playlists containing a song (PK is (playlist_id, content_id); we filter by content_id).
CREATE INDEX IF NOT EXISTS playlist_items_content_idx
    ON playlist_items (content_id);

-- Q8 new followers per day: time range scan.
CREATE INDEX IF NOT EXISTS follows_time_idx
    ON follows (followed_at);

-- FK columns used in joins (Postgres does NOT index FK columns automatically).
CREATE INDEX IF NOT EXISTS content_creator_idx
    ON content (creator_id);

CREATE INDEX IF NOT EXISTS sessions_listener_idx
    ON sessions (listener_id);

-- Analyze only tables in the final schema to avoid permission errors on system catalogs.
ANALYZE final.countries, final.listeners, final.creators, final.content,
        final.follows, final.playlists, final.playlist_items,
        final.sessions, final.play_events;

-- Trade-off: every index slows inserts into that table. play_events takes ~60
-- inserts/second (~5M/day), so we keep only 2 indexes there (+ PK) and skip e.g.
-- play_events(content_id) because Q3/Q4 scan the whole table anyway.