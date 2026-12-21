\set ON_ERROR_STOP on
BEGIN;

SELECT current_database() AS database_name
\gset
GRANT CONNECT ON DATABASE :"database_name" TO conference_app;

GRANT USAGE ON SCHEMA public TO conference_app;

GRANT SELECT, INSERT, UPDATE, DELETE ON
    conferences, participants, rooms, sessions, reports, registrations
TO conference_app;

GRANT SELECT ON
    tickets, session_registrations,
    conference_registration_summary, session_availability, conference_statistics
TO conference_app;

GRANT EXECUTE ON FUNCTION
    register_with_ticket(bigint, bigint, text),
    cancel_conference_registration(bigint),
    book_session(bigint, bigint)
TO conference_app;

GRANT EXECUTE ON PROCEDURE refresh_conference_statistics() TO conference_app;

COMMIT;
