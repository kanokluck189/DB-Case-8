-- D4: THE CRITICAL WRITE. One statement = one implicit transaction.
-- Usage (psql):  \set listener_id 20001
--                \set creator_id 1
--                \i follow.sql
--
-- Why it is safe:
--  * PK (listener_id, creator_id) makes a double follow impossible; ON CONFLICT DO NOTHING
--    turns the loser of a race into a no-op instead of an error.
--  * The counter is incremented by the number of rows REALLY inserted (0 or 1),
--    in the same statement -> follows and follower_count cannot drift apart.
--  * "SET follower_count = follower_count + n" is evaluated under the row lock, so
--    concurrent updates queue up instead of overwriting each other (no lost update).
--    (Never do: read the count into the app, add 1, write it back.)
SET search_path TO final, public;

WITH ins AS (
    INSERT INTO follows (listener_id, creator_id)
    VALUES (:listener_id, :creator_id)
    ON CONFLICT DO NOTHING
    RETURNING creator_id
)
UPDATE creators c
SET follower_count = follower_count + 1
FROM ins
WHERE c.id = ins.creator_id;

--RLS
ROLLBACK;

GRANT app_user TO postgres;

SELECT
    r.rolname AS role_name,
    m.rolname AS member_name
FROM pg_auth_members am
JOIN pg_roles r ON r.oid = am.roleid
JOIN pg_roles m ON m.oid = am.member
WHERE r.rolname = 'app_user';

BEGIN;

SET LOCAL ROLE app_user;
SET LOCAL wavecast.listener_id = '1';

SELECT * FROM final.playlists;

ROLLBACK;

-- Should see only listener 1's playlists
SELECT * FROM final.playlists;

-- Should see only listener 1's follows
BEGIN;

SET LOCAL ROLE app_user;

SET LOCAL wavecast.listener_id = '1';

SELECT current_user, session_user;

SELECT *
FROM final.follows;

ROLLBACK;

-- Should see only listener 1's listening history
BEGIN;

SET LOCAL ROLE app_user;

SET LOCAL wavecast.listener_id = '1';

SELECT current_user, session_user;
SELECT * FROM final.play_events;

ROLLBACK;

--Try to see listener 2's playlist
BEGIN;

SET LOCAL ROLE app_user;
SET LOCAL wavecast.listener_id = '1';

SELECT *
FROM final.playlists
WHERE listener_id = 2;

ROLLBACK;

