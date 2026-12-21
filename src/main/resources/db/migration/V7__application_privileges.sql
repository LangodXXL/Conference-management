REVOKE CREATE ON SCHEMA public FROM PUBLIC;

ALTER FUNCTION register_with_ticket(bigint, bigint, text) SECURITY DEFINER;
ALTER FUNCTION register_with_ticket(bigint, bigint, text) SET search_path TO pg_catalog, public, pg_temp;

ALTER FUNCTION cancel_conference_registration(bigint) SECURITY DEFINER;
ALTER FUNCTION cancel_conference_registration(bigint) SET search_path TO pg_catalog, public, pg_temp;

ALTER FUNCTION book_session(bigint, bigint) SECURITY DEFINER;
ALTER FUNCTION book_session(bigint, bigint) SET search_path TO pg_catalog, public, pg_temp;

ALTER FUNCTION audit_changes() SECURITY DEFINER;
ALTER FUNCTION audit_changes() SET search_path TO pg_catalog, public, pg_temp;

ALTER PROCEDURE refresh_conference_statistics() SECURITY DEFINER;
ALTER PROCEDURE refresh_conference_statistics() SET search_path TO pg_catalog, public, pg_temp;

REVOKE EXECUTE ON FUNCTION
    register_with_ticket(bigint, bigint, text),
    cancel_conference_registration(bigint),
    book_session(bigint, bigint),
    audit_changes()
FROM PUBLIC;

REVOKE EXECUTE ON PROCEDURE refresh_conference_statistics() FROM PUBLIC;
