\set ON_ERROR_STOP on
BEGIN;
SET LOCAL plpgsql.check_asserts = on;

DO $$
DECLARE
    event_day date := (statement_timestamp() AT TIME ZONE 'Europe/Moscow')::date + 5;
    conference_key bigint;
    past_key bigint;
    room_key bigint;
    first_session bigint;
    second_session bigint;
    participant_key bigint;
    rejected_participant bigint;
    ticket tickets;
    audit_before bigint;
    constraint_name text;
BEGIN
    INSERT INTO conferences (name, start_date, end_date, location, base_price)
    VALUES ('Transaction test', event_day, event_day, 'Москва', 2000) RETURNING id INTO conference_key;
    INSERT INTO conferences (name, start_date, end_date, location, base_price)
    VALUES ('Past transaction test', event_day - 10, event_day - 10, 'Москва', 1600)
    RETURNING id INTO past_key;
    INSERT INTO rooms (name, building, capacity) VALUES ('Transaction room', 'Test', 5)
    RETURNING id INTO room_key;
    INSERT INTO sessions (conference_id, room_id, title, start_time, end_time, capacity)
    VALUES (conference_key, room_key, 'First', event_day + TIME '10:00', event_day + TIME '11:00', 2)
    RETURNING id INTO first_session;
    INSERT INTO sessions (conference_id, room_id, title, start_time, end_time, capacity)
    VALUES (conference_key, room_key, 'Second', event_day + TIME '11:00', event_day + TIME '12:00', 2)
    RETURNING id INTO second_session;
    INSERT INTO participants (first_name, last_name, email) VALUES ('Anna', 'Test', 'transactions@example.test')
    RETURNING id INTO participant_key;
    INSERT INTO participants (first_name, last_name, email) VALUES ('Boris', 'Test', 'transactions-rejected@example.test')
    RETURNING id INTO rejected_participant;

    SELECT * INTO ticket FROM register_with_ticket(participant_key, conference_key, 'online');
    ASSERT ticket.id IS NOT NULL AND ticket.paid_price = 2000;
    ASSERT EXISTS (SELECT 1 FROM registrations WHERE id = ticket.registration_id AND status = 'registered');

    SELECT count(*) INTO audit_before FROM change_audit;
    BEGIN
        PERFORM register_with_ticket(rejected_participant, past_key, 'online');
        RAISE EXCEPTION 'Registration with a late purchase unexpectedly succeeded';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS constraint_name = CONSTRAINT_NAME;
        ASSERT constraint_name = 'ticket_sales_closed';
    END;
    ASSERT NOT EXISTS (SELECT 1 FROM registrations WHERE participant_id = rejected_participant);
    ASSERT (SELECT count(*) FROM change_audit) = audit_before;
    RAISE NOTICE 'Purchase verified, including rollback of registration and audit on closed sales';

    PERFORM book_session(first_session, ticket.registration_id);
    PERFORM book_session(second_session, ticket.registration_id);
    ASSERT (SELECT count(*) FROM change_audit) = audit_before;
    PERFORM set_config('conference_test.registration_id', ticket.registration_id::text, true);
END
$$;

CREATE FUNCTION pg_temp.reject_test_cancellation()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'Injected failure after removing bookings'
        USING ERRCODE = 'check_violation', CONSTRAINT = 'test_cancellation_failure';
END
$$;

CREATE TRIGGER test_cancel_failure BEFORE UPDATE OF status ON registrations
FOR EACH ROW WHEN (NEW.status = 'cancelled') EXECUTE FUNCTION pg_temp.reject_test_cancellation();

DO $$
DECLARE
    registration_key bigint := current_setting('conference_test.registration_id')::bigint;
    audit_before bigint := (SELECT count(*) FROM change_audit);
    constraint_name text;
BEGIN
    BEGIN
        PERFORM cancel_conference_registration(registration_key);
        RAISE EXCEPTION 'Cancellation unexpectedly succeeded';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS constraint_name = CONSTRAINT_NAME;
        ASSERT constraint_name = 'test_cancellation_failure';
    END;

    ASSERT (SELECT status FROM registrations WHERE id = registration_key) = 'registered';
    ASSERT (SELECT count(*) FROM session_registrations WHERE registration_id = registration_key) = 2;
    ASSERT EXISTS (SELECT 1 FROM tickets WHERE registration_id = registration_key);
    ASSERT (SELECT count(*) FROM change_audit) = audit_before;
    RAISE NOTICE 'Cancellation failure verified, including restoration of both bookings';
END
$$;

DROP TRIGGER test_cancel_failure ON registrations;

DO $$
DECLARE
    registration_key bigint := current_setting('conference_test.registration_id')::bigint;
    ticket_before jsonb := (SELECT to_jsonb(t) FROM tickets t WHERE registration_id = registration_key);
    registration registrations;
BEGIN
    SELECT * INTO registration FROM cancel_conference_registration(registration_key);
    ASSERT registration.status = 'cancelled';
    ASSERT NOT EXISTS (SELECT 1 FROM session_registrations WHERE registration_id = registration_key);
    ASSERT ticket_before = (SELECT to_jsonb(t) FROM tickets t WHERE registration_id = registration_key);
    ASSERT EXISTS (
        SELECT 1 FROM change_audit WHERE entity_name = 'registrations' AND entity_id = registration_key
          AND operation = 'UPDATE' AND old_data->>'status' = 'registered' AND new_data->>'status' = 'cancelled'
    );
    RAISE NOTICE 'Cancellation verified, including removal of both bookings and preservation of payment';
END
$$;

ROLLBACK;
