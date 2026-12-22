ALTER TABLE sessions DROP CONSTRAINT sessions_room_schedule_excl;
DROP EXTENSION btree_gist;

CREATE OR REPLACE FUNCTION enforce_session_booking()
RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    booked_session sessions%ROWTYPE;
BEGIN
    IF TG_TABLE_NAME = 'session_registrations' THEN
        SELECT * INTO STRICT booked_session FROM sessions WHERE id = NEW.session_id;
        IF NOT EXISTS (
            SELECT 1 FROM registrations
            WHERE id = NEW.registration_id
              AND conference_id = booked_session.conference_id
              AND status IN ('registered', 'attended')
        ) THEN
            RAISE EXCEPTION 'Booking requires an active registration for the session conference'
                USING ERRCODE = 'check_violation', CONSTRAINT = 'session_registration_active';
        END IF;
    ELSE
        booked_session := NEW;
        IF NEW.conference_id IS DISTINCT FROM OLD.conference_id
           AND EXISTS (SELECT 1 FROM session_registrations WHERE session_id = NEW.id) THEN
            RAISE EXCEPTION 'Cannot move a booked session to another conference'
                USING ERRCODE = 'check_violation', CONSTRAINT = 'session_registration_active';
        END IF;
    END IF;

    IF (SELECT count(*) FROM session_registrations WHERE session_id = booked_session.id) > booked_session.capacity THEN
        RAISE EXCEPTION 'Session % has more bookings than places', booked_session.id
            USING ERRCODE = 'check_violation', CONSTRAINT = 'session_booking_capacity';
    END IF;
    RETURN NULL;
END
$$;

DROP FUNCTION check_session_booking_capacity(bigint);
