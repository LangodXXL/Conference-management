DROP TRIGGER registrations_audit ON registrations;

CREATE TRIGGER registrations_audit
AFTER INSERT OR DELETE ON registrations
FOR EACH ROW EXECUTE FUNCTION audit_changes();

CREATE TRIGGER registrations_audit_update
AFTER UPDATE ON registrations
FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION audit_changes();

CREATE FUNCTION lock_session_booking()
RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    -- Version both rows so a conflicting repeatable-read snapshot fails with 40001.
    UPDATE registrations SET status = registrations.status WHERE id = NEW.registration_id;
    UPDATE sessions SET title = sessions.title WHERE id = NEW.session_id;
    RETURN NEW;
END
$$;

CREATE TRIGGER session_registrations_lock
BEFORE INSERT OR UPDATE OF session_id, registration_id ON session_registrations
FOR EACH ROW EXECUTE FUNCTION lock_session_booking();

CREATE FUNCTION register_with_ticket(participant_key bigint, conference_key bigint, payment_type text)
RETURNS tickets
LANGUAGE plpgsql AS $$
DECLARE
    registration_key bigint;
    purchased_ticket tickets;
BEGIN
    INSERT INTO registrations (participant_id, conference_id)
    VALUES (participant_key, conference_key)
    ON CONFLICT ON CONSTRAINT uq_registration DO NOTHING
    RETURNING id INTO registration_key;

    IF NOT FOUND THEN
        SELECT id INTO STRICT registration_key
        FROM registrations
        WHERE participant_id = participant_key AND conference_id = conference_key
        FOR UPDATE;
    END IF;

    INSERT INTO tickets (registration_id, paid_type)
    VALUES (registration_key, payment_type)
    RETURNING * INTO purchased_ticket;
    RETURN purchased_ticket;
END
$$;

CREATE FUNCTION cancel_conference_registration(registration_key bigint)
RETURNS registrations
LANGUAGE plpgsql AS $$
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
RETURNS session_registrations
LANGUAGE sql VOLATILE AS $$
    INSERT INTO session_registrations (session_id, registration_id)
    VALUES (session_key, registration_key)
    RETURNING *;
$$;
