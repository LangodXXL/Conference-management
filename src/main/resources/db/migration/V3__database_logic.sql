REVOKE CREATE ON SCHEMA public FROM PUBLIC;

CREATE FUNCTION enforce_ticket_purchase()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    registration registrations;
    conference_start timestamp;
BEGIN
    IF TG_OP = 'DELETE' OR (TG_OP = 'UPDATE' AND NEW IS DISTINCT FROM OLD) THEN
        RAISE EXCEPTION 'Cannot change a purchased ticket'
            USING ERRCODE = 'check_violation', CONSTRAINT = 'ticket_purchase_immutable';
    ELSIF TG_OP = 'UPDATE' THEN
        RETURN NEW;
    END IF;

    UPDATE registrations SET status = status WHERE id = NEW.registration_id RETURNING * INTO registration;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Registration % does not exist', NEW.registration_id
            USING ERRCODE = 'foreign_key_violation', CONSTRAINT = 'fk_ticket_registration';
    ELSIF registration.status = 'cancelled' THEN
        RAISE EXCEPTION 'Cannot buy a ticket for a cancelled registration'
            USING ERRCODE = 'check_violation', CONSTRAINT = 'ticket_registration_active';
    END IF;

    SELECT start_date::timestamp, base_price INTO conference_start, NEW.paid_price
    FROM conferences WHERE id = registration.conference_id FOR SHARE;
    NEW.date := statement_timestamp() AT TIME ZONE 'Europe/Moscow';
    IF NEW.date >= conference_start THEN
        RAISE EXCEPTION 'Ticket sales have closed'
            USING ERRCODE = 'check_violation', CONSTRAINT = 'ticket_sales_closed';
    ELSIF NEW.date >= conference_start - interval '24 hours' THEN
        NEW.paid_price := NEW.paid_price + 500;
    END IF;
    RETURN NEW;
END
$$;

CREATE FUNCTION enforce_session_booking()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    registration registrations;
    booked_session sessions;
    extra_seat integer := 0;
BEGIN
    IF TG_TABLE_NAME = 'session_registrations' THEN
        UPDATE registrations SET status = status WHERE id = NEW.registration_id RETURNING * INTO registration;
        UPDATE sessions SET title = title WHERE id = NEW.session_id RETURNING * INTO STRICT booked_session;
        IF registration.conference_id IS DISTINCT FROM booked_session.conference_id
           OR registration.status = 'cancelled' THEN
            RAISE EXCEPTION 'Booking requires an active registration for the session conference'
                USING ERRCODE = 'check_violation', CONSTRAINT = 'session_registration_active';
        END IF;
        IF TG_OP = 'INSERT' OR NEW.session_id <> OLD.session_id THEN
            extra_seat := 1;
        END IF;
    ELSE
        booked_session := NEW;
        IF NEW.conference_id <> OLD.conference_id
           AND EXISTS (SELECT 1 FROM session_registrations WHERE session_id = NEW.id) THEN
            RAISE EXCEPTION 'Cannot move a booked session to another conference'
                USING ERRCODE = 'check_violation', CONSTRAINT = 'session_registration_active';
        END IF;
    END IF;

    IF (SELECT count(*) FROM session_registrations WHERE session_id = booked_session.id)
        + extra_seat > booked_session.capacity THEN
        RAISE EXCEPTION 'Session % is full', booked_session.id
            USING ERRCODE = 'check_violation', CONSTRAINT = 'session_booking_capacity';
    END IF;
    RETURN NEW;
END
$$;

CREATE FUNCTION enforce_registration_history()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    identity_changed boolean := (OLD.participant_id, OLD.conference_id)
        IS DISTINCT FROM (NEW.participant_id, NEW.conference_id);
BEGIN
    IF identity_changed AND EXISTS (SELECT 1 FROM tickets WHERE registration_id = OLD.id) THEN
        RAISE EXCEPTION 'Cannot change participant or conference of a paid registration'
            USING ERRCODE = 'check_violation', CONSTRAINT = 'paid_registration_immutable';
    END IF;
    IF (identity_changed OR NEW.status = 'cancelled')
       AND EXISTS (SELECT 1 FROM session_registrations WHERE registration_id = OLD.id) THEN
        RAISE EXCEPTION 'Remove session bookings before changing the registration'
            USING ERRCODE = 'check_violation', CONSTRAINT = 'session_registration_active';
    END IF;
    RETURN NEW;
END
$$;

CREATE TABLE change_audit (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    entity_name text NOT NULL,
    entity_id bigint NOT NULL,
    operation text NOT NULL,
    changed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    old_data jsonb,
    new_data jsonb
);

CREATE FUNCTION audit_changes()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP = 'UPDATE' AND OLD IS NOT DISTINCT FROM NEW THEN
        RETURN NULL;
    END IF;
    INSERT INTO change_audit (entity_name, entity_id, operation, old_data, new_data)
    VALUES (TG_TABLE_NAME, coalesce(NEW.id, OLD.id), TG_OP,
            CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) END,
            CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) END);
    RETURN NULL;
END
$$;

REVOKE EXECUTE ON FUNCTION audit_changes() FROM PUBLIC;

CREATE TRIGGER tickets_purchase
BEFORE INSERT OR UPDATE OR DELETE ON tickets FOR EACH ROW EXECUTE FUNCTION enforce_ticket_purchase();

CREATE TRIGGER session_registrations_validate
BEFORE INSERT OR UPDATE OF session_id, registration_id ON session_registrations
FOR EACH ROW EXECUTE FUNCTION enforce_session_booking();

CREATE TRIGGER sessions_booking_capacity
BEFORE UPDATE OF conference_id, capacity ON sessions FOR EACH ROW EXECUTE FUNCTION enforce_session_booking();

CREATE TRIGGER registrations_preserve_history
BEFORE UPDATE OF participant_id, conference_id, status ON registrations
FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION enforce_registration_history();

CREATE TRIGGER registrations_audit
AFTER INSERT OR UPDATE OR DELETE ON registrations FOR EACH ROW EXECUTE FUNCTION audit_changes();

CREATE TRIGGER tickets_audit
AFTER INSERT OR UPDATE OR DELETE ON tickets FOR EACH ROW EXECUTE FUNCTION audit_changes();
