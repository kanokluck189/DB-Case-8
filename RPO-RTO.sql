SET search_path TO final, public;

SELECT
    application_name,
    client_addr,
    state,
    pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn)) AS replay_lag_bytes,
    replay_lag AS replay_lag_time
FROM pg_stat_replication;

--RPO
SELECT
    archived_count,
    last_archived_wal,
    last_archived_time,
    now() - last_archived_time AS time_since_last_archive,
    failed_count,
    last_failed_wal,
    last_failed_time
FROM pg_stat_archiver;

--RTO
SELECT
    pg_is_in_recovery() AS in_recovery,
    pg_last_wal_receive_lsn() AS received_lsn,
    pg_last_wal_replay_lsn() AS replayed_lsn,
    pg_size_pretty(pg_wal_lsn_diff(pg_last_wal_receive_lsn(), pg_last_wal_replay_lsn())) AS apply_backlog,
    now() - pg_last_xact_replay_timestamp() AS replay_delay;

--PITR
SELECT
    pg_is_in_recovery() AS in_recovery,
    pg_last_wal_receive_lsn() AS received_lsn,
    pg_last_wal_replay_lsn() AS replayed_lsn,
    pg_size_pretty(pg_wal_lsn_diff(pg_last_wal_receive_lsn(), pg_last_wal_replay_lsn())) AS apply_backlog,
    pg_last_xact_replay_timestamp() AS last_replayed_xact_time,
    now() - pg_last_xact_replay_timestamp() AS replay_lag
FROM pg_stat_wal_receiver;

SELECT
    pg_postmaster_start_time() AS server_started_at,
    now() - pg_postmaster_start_time() AS uptime_since_start,
    pg_conf_load_time() AS config_loaded_at;

