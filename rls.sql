
-- =========================================================
-- WaveCast D2: ROW LEVEL SECURITY
-- PostgreSQL 14+
-- Schema: final
-- Run AFTER D2_schema.sql
-- =========================================================

-- 1. SCHEMA
SET search_path TO final, public;

-- ---------------------------------------------------------
-- 2. CREATE APPLICATION ROLE
-- ---------------------------------------------------------

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_roles
        WHERE rolname = 'app_user'
    ) THEN
        CREATE ROLE app_user NOLOGIN;
    END IF;
END
$$;

-- ---------------------------------------------------------
-- 3. CURRENT LISTENER FUNCTION
-- ---------------------------------------------------------

CREATE OR REPLACE FUNCTION final.current_listener_id()
RETURNS bigint
LANGUAGE sql
STABLE
AS $$
    SELECT NULLIF(
        current_setting('wavecast.listener_id', true),
        ''
    )::bigint;
$$;

GRANT USAGE ON SCHEMA final TO app_user;

GRANT EXECUTE
ON FUNCTION final.current_listener_id()
TO app_user;


-- ---------------------------------------------------------
-- 4. TABLE PRIVILEGES
-- ---------------------------------------------------------

-- Public read
GRANT SELECT ON
    final.countries,
    final.creators,
    final.content
TO app_user;

-- Listeners
GRANT SELECT ON final.listeners TO app_user;

GRANT UPDATE (display_name)
ON final.listeners TO app_user;

-- Follows
GRANT SELECT, INSERT, DELETE
ON final.follows TO app_user;

-- Playlists
GRANT SELECT, INSERT, UPDATE, DELETE
ON final.playlists TO app_user;

-- Playlist items
GRANT SELECT, INSERT, UPDATE, DELETE
ON final.playlist_items TO app_user;

-- Sessions
GRANT SELECT, INSERT, UPDATE
ON final.sessions TO app_user;

-- Play events
GRANT SELECT, INSERT
ON final.play_events TO app_user;


-- ---------------------------------------------------------
-- 5. ENABLE ROW LEVEL SECURITY
-- ---------------------------------------------------------

ALTER TABLE final.listeners ENABLE ROW LEVEL SECURITY;
ALTER TABLE final.follows ENABLE ROW LEVEL SECURITY;
ALTER TABLE final.playlists ENABLE ROW LEVEL SECURITY;
ALTER TABLE final.playlist_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE final.sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE final.play_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE final.creators ENABLE ROW LEVEL SECURITY;
ALTER TABLE final.content ENABLE ROW LEVEL SECURITY;

-- Do not FORCE RLS here.
-- app_user must not own these tables or have BYPASSRLS.
-- The follow trigger uses SECURITY DEFINER to update creators.


-- ---------------------------------------------------------
-- 6. LISTENERS
-- ---------------------------------------------------------

DROP POLICY IF EXISTS listeners_select_own
ON final.listeners;

CREATE POLICY listeners_select_own
ON final.listeners
FOR SELECT
TO app_user
USING (
    id = final.current_listener_id()
);

DROP POLICY IF EXISTS listeners_update_own
ON final.listeners;

CREATE POLICY listeners_update_own
ON final.listeners
FOR UPDATE
TO app_user
USING (
    id = final.current_listener_id()
)
WITH CHECK (
    id = final.current_listener_id()
);


-- ---------------------------------------------------------
-- 7. CREATORS
-- Public read only for app_user.
-- No direct UPDATE permission.
-- ---------------------------------------------------------

DROP POLICY IF EXISTS creators_public_read
ON final.creators;

CREATE POLICY creators_public_read
ON final.creators
FOR SELECT
TO app_user
USING (true);


-- ---------------------------------------------------------
-- 8. CONTENT
-- Public read.
-- ---------------------------------------------------------

DROP POLICY IF EXISTS content_public_read
ON final.content;

CREATE POLICY content_public_read
ON final.content
FOR SELECT
TO app_user
USING (true);


-- ---------------------------------------------------------
-- 9. FOLLOWS
-- ---------------------------------------------------------

DROP POLICY IF EXISTS follows_select_own
ON final.follows;

CREATE POLICY follows_select_own
ON final.follows
FOR SELECT
TO app_user
USING (
    listener_id = final.current_listener_id()
);

DROP POLICY IF EXISTS follows_insert_own
ON final.follows;

CREATE POLICY follows_insert_own
ON final.follows
FOR INSERT
TO app_user
WITH CHECK (
    listener_id = final.current_listener_id()
);

DROP POLICY IF EXISTS follows_delete_own
ON final.follows;

CREATE POLICY follows_delete_own
ON final.follows
FOR DELETE
TO app_user
USING (
    listener_id = final.current_listener_id()
);


-- ---------------------------------------------------------
-- 10. PLAYLISTS
-- ---------------------------------------------------------

DROP POLICY IF EXISTS playlists_select_own
ON final.playlists;

CREATE POLICY playlists_select_own
ON final.playlists
FOR SELECT
TO app_user
USING (
    listener_id = final.current_listener_id()
);

DROP POLICY IF EXISTS playlists_insert_own
ON final.playlists;

CREATE POLICY playlists_insert_own
ON final.playlists
FOR INSERT
TO app_user
WITH CHECK (
    listener_id = final.current_listener_id()
);

DROP POLICY IF EXISTS playlists_update_own
ON final.playlists;

CREATE POLICY playlists_update_own
ON final.playlists
FOR UPDATE
TO app_user
USING (
    listener_id = final.current_listener_id()
)
WITH CHECK (
    listener_id = final.current_listener_id()
);

DROP POLICY IF EXISTS playlists_delete_own
ON final.playlists;

CREATE POLICY playlists_delete_own
ON final.playlists
FOR DELETE
TO app_user
USING (
    listener_id = final.current_listener_id()
);


-- ---------------------------------------------------------
-- 11. PLAYLIST ITEMS
-- Ownership inherited from playlists.
-- ---------------------------------------------------------

DROP POLICY IF EXISTS playlist_items_select_own
ON final.playlist_items;

CREATE POLICY playlist_items_select_own
ON final.playlist_items
FOR SELECT
TO app_user
USING (
    EXISTS (
        SELECT 1
        FROM final.playlists p
        WHERE p.id = playlist_items.playlist_id
          AND p.listener_id = final.current_listener_id()
    )
);

DROP POLICY IF EXISTS playlist_items_insert_own
ON final.playlist_items;

CREATE POLICY playlist_items_insert_own
ON final.playlist_items
FOR INSERT
TO app_user
WITH CHECK (
    EXISTS (
        SELECT 1
        FROM final.playlists p
        WHERE p.id = playlist_items.playlist_id
          AND p.listener_id = final.current_listener_id()
    )
);

DROP POLICY IF EXISTS playlist_items_update_own
ON final.playlist_items;

CREATE POLICY playlist_items_update_own
ON final.playlist_items
FOR UPDATE
TO app_user
USING (
    EXISTS (
        SELECT 1
        FROM final.playlists p
        WHERE p.id = playlist_items.playlist_id
          AND p.listener_id = final.current_listener_id()
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1
        FROM final.playlists p
        WHERE p.id = playlist_items.playlist_id
          AND p.listener_id = final.current_listener_id()
    )
);

DROP POLICY IF EXISTS playlist_items_delete_own
ON final.playlist_items;

CREATE POLICY playlist_items_delete_own
ON final.playlist_items
FOR DELETE
TO app_user
USING (
    EXISTS (
        SELECT 1
        FROM final.playlists p
        WHERE p.id = playlist_items.playlist_id
          AND p.listener_id = final.current_listener_id()
    )
);


-- ---------------------------------------------------------
-- 12. SESSIONS
-- ---------------------------------------------------------

DROP POLICY IF EXISTS sessions_select_own
ON final.sessions;

CREATE POLICY sessions_select_own
ON final.sessions
FOR SELECT
TO app_user
USING (
    listener_id = final.current_listener_id()
);

DROP POLICY IF EXISTS sessions_insert_own
ON final.sessions;

CREATE POLICY sessions_insert_own
ON final.sessions
FOR INSERT
TO app_user
WITH CHECK (
    listener_id = final.current_listener_id()
);

DROP POLICY IF EXISTS sessions_update_own
ON final.sessions;

CREATE POLICY sessions_update_own
ON final.sessions
FOR UPDATE
TO app_user
USING (
    listener_id = final.current_listener_id()
)
WITH CHECK (
    listener_id = final.current_listener_id()
);


-- ---------------------------------------------------------
-- 13. PLAY EVENTS
-- Own events only.
-- Session must belong to the same listener.
-- ---------------------------------------------------------

DROP POLICY IF EXISTS play_events_select_own
ON final.play_events;

CREATE POLICY play_events_select_own
ON final.play_events
FOR SELECT
TO app_user
USING (
    listener_id = final.current_listener_id()
);

DROP POLICY IF EXISTS play_events_insert_own
ON final.play_events;

CREATE POLICY play_events_insert_own
ON final.play_events
FOR INSERT
TO app_user
WITH CHECK (
    listener_id = final.current_listener_id()
    AND EXISTS (
        SELECT 1
        FROM final.sessions s
        WHERE s.id = play_events.session_id
          AND s.listener_id = final.current_listener_id()
    )
);


-- =========================================================
-- END OF RLS
-- =========================================================
