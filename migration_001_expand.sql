SET search_path TO final, public;

ROLLBACK;
ABORT;

SET lock_timeout = '5s';

ALTER TABLE play_events
    VALIDATE CONSTRAINT chk_seconds_played_nonneg;

DROP INDEX CONCURRENTLY IF EXISTS idx_creators_is_verified;

CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_creators_is_verified
    ON creators (id)
    WHERE is_verified = true;

VACUUM (ANALYZE) creators;

VACUUM (ANALYZE) play_events;