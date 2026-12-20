CREATE EXTENSION IF NOT EXISTS btree_gist;

ALTER TABLE tickets ALTER COLUMN paid_price TYPE numeric(11, 2);

ALTER TABLE sessions
    ADD CONSTRAINT sessions_room_schedule_excl
    EXCLUDE USING gist (room_id WITH =, tsrange(start_time, end_time, '[)') WITH &&);

CREATE FUNCTION conference_ticket_price(conference_key bigint, purchased_at timestamp)
RETURNS numeric
LANGUAGE plpgsql STABLE STRICT AS $$
DECLARE
    conference_start timestamp;
    price numeric;
BEGIN
    SELECT start_date::timestamp, base_price INTO STRICT conference_start, price
    FROM conferences WHERE id = conference_key;

    IF purchased_at >= conference_start THEN
        RAISE EXCEPTION 'Ticket sales for conference % have closed', conference_key
            USING ERRCODE = 'check_violation', CONSTRAINT = 'ticket_sales_closed';
    END IF;

    IF purchased_at >= conference_start - interval '24 hours' THEN
        RETURN price + 500;
    END IF;
    RETURN price;
END
$$;

CREATE FUNCTION enforce_ticket_purchase()
RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    registration registrations%ROWTYPE;
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Cannot delete a purchased ticket'
            USING ERRCODE = 'check_violation', CONSTRAINT = 'ticket_purchase_immutable';
    END IF;
    IF TG_OP = 'UPDATE' THEN
        IF (NEW.registration_id, NEW.date, NEW.paid_price)
                IS DISTINCT FROM (OLD.registration_id, OLD.date, OLD.paid_price) THEN
            RAISE EXCEPTION 'Ticket registration, purchase date and paid price are immutable'
                USING ERRCODE = 'check_violation', CONSTRAINT = 'ticket_purchase_immutable';
        END IF;
        RETURN NEW;
    END IF;

    SELECT * INTO registration FROM registrations WHERE id = NEW.registration_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Registration % does not exist', NEW.registration_id
            USING ERRCODE = 'foreign_key_violation', CONSTRAINT = 'fk_ticket_registration';
    END IF;
    IF registration.status = 'cancelled' THEN
        RAISE EXCEPTION 'Cannot buy a ticket for cancelled registration %', registration.id
            USING ERRCODE = 'check_violation', CONSTRAINT = 'ticket_registration_active';
    END IF;

    NEW.date := statement_timestamp() AT TIME ZONE 'Europe/Moscow';
    NEW.paid_price := conference_ticket_price(registration.conference_id, NEW.date);
    RETURN NEW;
END
$$;

CREATE TRIGGER tickets_purchase
BEFORE INSERT OR UPDATE OF registration_id, date, paid_price OR DELETE ON tickets
FOR EACH ROW EXECUTE FUNCTION enforce_ticket_purchase();

CREATE FUNCTION enforce_session_room_capacity()
RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_TABLE_NAME = 'sessions' THEN
        IF EXISTS (SELECT 1 FROM rooms WHERE id = NEW.room_id AND capacity < NEW.capacity) THEN
            RAISE EXCEPTION 'Session % exceeds room capacity', NEW.id
                USING ERRCODE = 'check_violation', CONSTRAINT = 'session_room_capacity';
        END IF;
    ELSIF EXISTS (SELECT 1 FROM sessions WHERE room_id = NEW.id AND capacity > NEW.capacity) THEN
        RAISE EXCEPTION 'New capacity of room % is below a scheduled session capacity', NEW.id
            USING ERRCODE = 'check_violation', CONSTRAINT = 'session_room_capacity';
    END IF;
    RETURN NULL;
END
$$;

CREATE FUNCTION check_session_report_duration(session_key bigint)
RETURNS void
LANGUAGE plpgsql STABLE AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM sessions s
        JOIN reports r ON r.session_id = s.id
        WHERE s.id = session_key
        GROUP BY s.id
        HAVING sum(r.duration_minutes) * interval '1 minute' > s.end_time - s.start_time
    ) THEN
        RAISE EXCEPTION 'Total report duration exceeds the duration of session %', session_key
            USING ERRCODE = 'check_violation', CONSTRAINT = 'session_report_duration';
    END IF;
END
$$;

CREATE FUNCTION enforce_report_duration()
RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_TABLE_NAME = 'reports' THEN
        PERFORM check_session_report_duration(NEW.session_id);
    ELSE
        PERFORM check_session_report_duration(NEW.id);
    END IF;
    RETURN NULL;
END
$$;

CREATE FUNCTION check_session_booking_capacity(session_key bigint)
RETURNS void
LANGUAGE plpgsql STABLE AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM sessions s
        JOIN session_registrations b ON b.session_id = s.id
        WHERE s.id = session_key
        GROUP BY s.id
        HAVING count(*) > s.capacity
    ) THEN
        RAISE EXCEPTION 'Session % has more bookings than places', session_key
            USING ERRCODE = 'check_violation', CONSTRAINT = 'session_booking_capacity';
    END IF;
END
$$;

CREATE FUNCTION enforce_session_booking()
RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_TABLE_NAME = 'session_registrations' THEN
        IF NOT EXISTS (
            SELECT 1
            FROM registrations r
            JOIN sessions s ON s.conference_id = r.conference_id
            WHERE r.id = NEW.registration_id AND s.id = NEW.session_id
              AND r.status IN ('registered', 'attended')
        ) THEN
            RAISE EXCEPTION 'Booking requires an active registration for the session conference'
                USING ERRCODE = 'check_violation', CONSTRAINT = 'session_registration_active';
        END IF;
        PERFORM check_session_booking_capacity(NEW.session_id);
    ELSE
        IF NEW.conference_id IS DISTINCT FROM OLD.conference_id
           AND EXISTS (SELECT 1 FROM session_registrations WHERE session_id = NEW.id) THEN
            RAISE EXCEPTION 'Cannot move booked session % to another conference', NEW.id
                USING ERRCODE = 'check_violation', CONSTRAINT = 'session_registration_active';
        END IF;
        PERFORM check_session_booking_capacity(NEW.id);
    END IF;
    RETURN NULL;
END
$$;

CREATE FUNCTION enforce_registration_history()
RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    identity_changed boolean := (OLD.participant_id, OLD.conference_id)
        IS DISTINCT FROM (NEW.participant_id, NEW.conference_id);
BEGIN
    IF identity_changed AND EXISTS (SELECT 1 FROM tickets WHERE registration_id = OLD.id) THEN
        RAISE EXCEPTION 'Cannot change participant or conference of paid registration %', OLD.id
            USING ERRCODE = 'check_violation', CONSTRAINT = 'paid_registration_immutable';
    END IF;
    IF (identity_changed OR NEW.status = 'cancelled')
       AND EXISTS (SELECT 1 FROM session_registrations WHERE registration_id = OLD.id) THEN
        RAISE EXCEPTION 'Remove session bookings before changing or cancelling registration %', OLD.id
            USING ERRCODE = 'check_violation', CONSTRAINT = 'session_registration_active';
    END IF;
    RETURN NEW;
END
$$;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM sessions s JOIN rooms r ON r.id = s.room_id
        WHERE s.capacity > r.capacity
    ) THEN
        RAISE EXCEPTION 'Existing sessions exceed room capacity';
    END IF;
    IF EXISTS (
        SELECT 1
        FROM sessions s
        JOIN reports r ON r.session_id = s.id
        GROUP BY s.id
        HAVING sum(r.duration_minutes) * interval '1 minute' > s.end_time - s.start_time
    ) THEN
        RAISE EXCEPTION 'Existing reports exceed session duration';
    END IF;
    IF EXISTS (
        SELECT 1
        FROM session_registrations b
        JOIN sessions s ON s.id = b.session_id
        JOIN registrations r ON r.id = b.registration_id
        WHERE r.conference_id <> s.conference_id OR r.status = 'cancelled'
    ) THEN
        RAISE EXCEPTION 'Existing bookings lack active registrations for the session conference';
    END IF;
    IF EXISTS (
        SELECT 1
        FROM session_registrations b JOIN sessions s ON s.id = b.session_id
        GROUP BY s.id HAVING count(*) > s.capacity
    ) THEN
        RAISE EXCEPTION 'Existing bookings exceed session capacity';
    END IF;
END
$$;

CREATE TRIGGER sessions_room_capacity
AFTER INSERT OR UPDATE OF room_id, capacity ON sessions
FOR EACH ROW EXECUTE FUNCTION enforce_session_room_capacity();

CREATE TRIGGER rooms_session_capacity
AFTER UPDATE OF capacity ON rooms
FOR EACH ROW EXECUTE FUNCTION enforce_session_room_capacity();

CREATE TRIGGER reports_session_duration
AFTER INSERT OR UPDATE OF session_id, duration_minutes ON reports
FOR EACH ROW EXECUTE FUNCTION enforce_report_duration();

CREATE TRIGGER sessions_report_duration
AFTER UPDATE OF start_time, end_time ON sessions
FOR EACH ROW EXECUTE FUNCTION enforce_report_duration();

CREATE TRIGGER session_registrations_validate
AFTER INSERT OR UPDATE OF session_id, registration_id ON session_registrations
FOR EACH ROW EXECUTE FUNCTION enforce_session_booking();

CREATE TRIGGER sessions_booking_capacity
AFTER UPDATE OF conference_id, capacity ON sessions
FOR EACH ROW EXECUTE FUNCTION enforce_session_booking();

CREATE TRIGGER registrations_preserve_history
BEFORE UPDATE OF participant_id, conference_id, status ON registrations
FOR EACH ROW EXECUTE FUNCTION enforce_registration_history();

CREATE TABLE change_audit (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    entity_name text NOT NULL CHECK (entity_name IN ('registrations', 'tickets')),
    entity_id bigint NOT NULL,
    operation text NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    changed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    old_data jsonb,
    new_data jsonb,
    CONSTRAINT audit_operation_data CHECK (
        (old_data IS NOT NULL) = (operation IN ('UPDATE', 'DELETE'))
        AND (new_data IS NOT NULL) = (operation IN ('INSERT', 'UPDATE'))
    )
);

CREATE FUNCTION audit_changes()
RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO change_audit (entity_name, entity_id, operation, old_data, new_data)
    VALUES (
        TG_TABLE_NAME, coalesce(NEW.id, OLD.id), TG_OP,
        CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) END,
        CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) END
    );
    RETURN NULL;
END
$$;

CREATE TRIGGER registrations_audit
AFTER INSERT OR UPDATE OR DELETE ON registrations
FOR EACH ROW EXECUTE FUNCTION audit_changes();

CREATE TRIGGER tickets_audit
AFTER INSERT OR UPDATE OR DELETE ON tickets
FOR EACH ROW EXECUTE FUNCTION audit_changes();
