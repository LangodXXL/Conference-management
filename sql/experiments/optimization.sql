\set ON_ERROR_STOP on
\pset pager off

SELECT r.conference_id, r.id AS registration_id
FROM registrations r
JOIN participants p ON p.id = r.participant_id
WHERE p.email = 'performance-251-1@example.test'
\gset

SELECT (SELECT count(*) FROM registrations) AS registrations,
       (SELECT count(*) FROM tickets) AS tickets,
       (SELECT count(*) FROM session_registrations) AS bookings;

VACUUM (ANALYZE) registrations, tickets, session_registrations;
BEGIN;
DROP INDEX IF EXISTS registrations_conference_status_id_idx,
                     tickets_date_idx,
                     session_registrations_registration_id_idx;

\echo BEFORE WARMUP
\ir optimization_queries.sql
\echo BEFORE RUN 1
\ir optimization_queries.sql
\echo BEFORE RUN 2
\ir optimization_queries.sql
\echo BEFORE RUN 3
\ir optimization_queries.sql

\ir ../../src/main/resources/db/migration/V6__operational_indexes.sql

\echo AFTER WARMUP
\ir optimization_queries.sql
\echo AFTER RUN 1
\ir optimization_queries.sql
\echo AFTER RUN 2
\ir optimization_queries.sql
\echo AFTER RUN 3
\ir optimization_queries.sql

ROLLBACK;
