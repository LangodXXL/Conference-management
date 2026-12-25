CREATE FUNCTION register_with_ticket(participant_key bigint, conference_key bigint, payment_type text)
RETURNS tickets LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    registration_key bigint;
    purchased_ticket tickets;
BEGIN
    INSERT INTO registrations (participant_id, conference_id)
    VALUES (participant_key, conference_key)
    ON CONFLICT ON CONSTRAINT uq_registration DO UPDATE SET status = registrations.status
    RETURNING id INTO registration_key;

    INSERT INTO tickets (registration_id, paid_type)
    VALUES (registration_key, payment_type)
    RETURNING * INTO purchased_ticket;
    RETURN purchased_ticket;
END
$$;

CREATE FUNCTION cancel_conference_registration(registration_key bigint)
RETURNS registrations LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    registration registrations;
BEGIN
    SELECT * INTO STRICT registration FROM registrations WHERE id = registration_key FOR UPDATE;
    IF registration.status <> 'cancelled' THEN
        DELETE FROM session_registrations WHERE registration_id = registration_key;
        UPDATE registrations SET status = 'cancelled' WHERE id = registration_key
        RETURNING * INTO registration;
    END IF;
    RETURN registration;
END
$$;

CREATE FUNCTION book_session(session_key bigint, registration_key bigint)
RETURNS session_registrations LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp AS $$
    INSERT INTO session_registrations (session_id, registration_id)
    VALUES (session_key, registration_key)
    RETURNING *;
$$;

REVOKE EXECUTE ON FUNCTION register_with_ticket(bigint, bigint, text),
    cancel_conference_registration(bigint), book_session(bigint, bigint) FROM PUBLIC;
