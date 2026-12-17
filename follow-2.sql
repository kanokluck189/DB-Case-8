
-- =========================================================
-- WaveCast: FOLLOW / UNFOLLOW
-- PostgreSQL 14+
-- Schema: final
-- Run AFTER D2_schema.sql and rls.sql
-- =========================================================

SET search_path TO final, public;


-- ---------------------------------------------------------
-- 1. TRIGGER FUNCTION
-- Automatically maintain creators.follower_count
-- ---------------------------------------------------------

CREATE OR REPLACE FUNCTION final.update_follower_count()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, final
AS $$
BEGIN

    -- FOLLOW
    IF TG_OP = 'INSERT' THEN

        UPDATE final.creators
        SET follower_count = follower_count + 1
        WHERE id = NEW.creator_id;

        RETURN NEW;

    -- UNFOLLOW
    ELSIF TG_OP = 'DELETE' THEN

        UPDATE final.creators
        SET follower_count = follower_count - 1
        WHERE id = OLD.creator_id;

        RETURN OLD;

    END IF;

    RETURN NULL;

END;
$$;


-- ---------------------------------------------------------
-- 2. INSERT TRIGGER
-- Increase follower_count after a successful follow.
-- ---------------------------------------------------------

DROP TRIGGER IF EXISTS trg_follow_insert
ON final.follows;

CREATE TRIGGER trg_follow_insert
AFTER INSERT ON final.follows
FOR EACH ROW
EXECUTE FUNCTION final.update_follower_count();


-- ---------------------------------------------------------
-- 3. DELETE TRIGGER
-- Decrease follower_count after a successful unfollow.
-- ---------------------------------------------------------

DROP TRIGGER IF EXISTS trg_follow_delete
ON final.follows;

CREATE TRIGGER trg_follow_delete
AFTER DELETE ON final.follows
FOR EACH ROW
EXECUTE FUNCTION final.update_follower_count();


-- ---------------------------------------------------------
-- 4. FUNCTION PERMISSIONS
-- Trigger execution does not require app_user to have
-- direct permission to call this function.
-- ---------------------------------------------------------

REVOKE ALL
ON FUNCTION final.update_follower_count()
FROM PUBLIC;


-- =========================================================
-- END OF FOLLOW IMPLEMENTATION
-- =========================================================
