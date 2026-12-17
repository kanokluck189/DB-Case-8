-- WaveCast schema (D2). Runs on an EMPTY PostgreSQL 14+ database.
-- Normal form: 3NF, with ONE deliberate denormalisation: creators.follower_count
-- (see the note at the bottom and the critical write in follow.sql).

CREATE SCHEMA IF NOT EXISTS final;
SET search_path TO final, public;

CREATE TABLE countries (
    code  char(2)  PRIMARY KEY CHECK (code = upper(code)),
    name  text     NOT NULL UNIQUE
);

CREATE TABLE listeners (
    id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    display_name  text        NOT NULL,
    email         text        NOT NULL UNIQUE,
    country_code  char(2)     NOT NULL REFERENCES countries(code),
    created_at    timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE creators (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name            text        NOT NULL UNIQUE,
    country_code    char(2)     NOT NULL REFERENCES countries(code),
    -- DELIBERATE DENORMALISATION: derivable from count(*) on follows,
    -- kept here so the "followers" number is a O(1) read.
    follower_count  integer     NOT NULL DEFAULT 0 CHECK (follower_count >= 0),
    created_at      timestamptz NOT NULL DEFAULT now()
);

-- Episodes and songs share one table: both are "something you can play".
CREATE TABLE content (
    id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    creator_id    bigint      NOT NULL REFERENCES creators(id),
    kind          text        NOT NULL CHECK (kind IN ('episode', 'song')),
    title         text        NOT NULL,
    duration_sec  integer     NOT NULL CHECK (duration_sec > 0),
    published_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE follows (
    listener_id  bigint      NOT NULL REFERENCES listeners(id),
    creator_id   bigint      NOT NULL REFERENCES creators(id),
    followed_at  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (listener_id, creator_id)      -- a listener can follow a creator once
);

CREATE TABLE playlists (
    id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    listener_id bigint      NOT NULL REFERENCES listeners(id),
    name        text        NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    UNIQUE (listener_id, name)
);

CREATE TABLE playlist_items (
    playlist_id bigint  NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
    content_id  bigint  NOT NULL REFERENCES content(id),
    position    integer NOT NULL CHECK (position > 0),
    PRIMARY KEY (playlist_id, content_id),
    UNIQUE (playlist_id, position)
);

-- A session = one continuous listening period on one device.
CREATE TABLE sessions (
    id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    listener_id  bigint      NOT NULL REFERENCES listeners(id),
    device_type  text        NOT NULL CHECK (device_type IN ('phone', 'desktop', 'tablet', 'smart_speaker', 'car')),
    started_at   timestamptz NOT NULL,
    ended_at     timestamptz NOT NULL,
    CHECK (ended_at > started_at)
);

-- ~5 million rows/day -> partitioned by month. The partition key must be part of the PK.
CREATE TABLE play_events (
    id             bigint GENERATED ALWAYS AS IDENTITY,
    listener_id    bigint      NOT NULL REFERENCES listeners(id),
    content_id     bigint      NOT NULL REFERENCES content(id),
    session_id     bigint      NOT NULL REFERENCES sessions(id),
    started_at     timestamptz NOT NULL,
    seconds_played integer     NOT NULL CHECK (seconds_played >= 0),
    PRIMARY KEY (id, started_at)
) PARTITION BY RANGE (started_at);

CREATE TABLE play_events_2026_09 PARTITION OF play_events FOR VALUES FROM ('2026-09-01') TO ('2026-10-01');
CREATE TABLE play_events_2026_10 PARTITION OF play_events FOR VALUES FROM ('2026-10-01') TO ('2026-11-01');
CREATE TABLE play_events_2026_11 PARTITION OF play_events FOR VALUES FROM ('2026-11-01') TO ('2026-12-01');
CREATE TABLE play_events_2026_12 PARTITION OF play_events FOR VALUES FROM ('2026-12-01') TO ('2027-01-01');
CREATE TABLE play_events_2027_01 PARTITION OF play_events FOR VALUES FROM ('2027-01-01') TO ('2027-02-01');

-- NOTE on normal form / denormalisation
-- * 3NF: every non-key column depends only on the key of its table. country of a
--   listener lives in listeners, creator of a song in content, device in sessions.
-- * Deliberate denormalisation: creators.follower_count. Rationale: viral creators
--   are read far more often than followed; the value is kept correct by updating it
--   in the SAME statement as the insert into follows (follow.sql).
-- * Secondary indexes are NOT here on purpose: see indexes.sql (before/after EXPLAIN).