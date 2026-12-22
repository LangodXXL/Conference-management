\set ON_ERROR_STOP on
BEGIN;
SET LOCAL plpgsql.check_asserts = on;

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
    event_day date := (statement_timestamp() AT TIME ZONE 'Europe/Moscow')::date + 5;
    conference_key bigint;
    past_key bigint;
    room_key bigint;
    first_session bigint;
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
    BEGIN
        PERFORM cancel_conference_registration(ticket.registration_id);
        RAISE EXCEPTION 'Cancellation unexpectedly succeeded';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS constraint_name = CONSTRAINT_NAME;
        ASSERT constraint_name = 'test_cancellation_failure';
    END;
    ASSERT (SELECT status FROM registrations WHERE id = ticket.registration_id) = 'registered';
    ASSERT EXISTS (SELECT 1 FROM session_registrations WHERE registration_id = ticket.registration_id);
    ASSERT (SELECT count(*) FROM change_audit) = audit_before;
    RAISE NOTICE 'Cancellation rolled back, including deletion of the booking';

    DROP TRIGGER test_cancel_failure ON registrations;
    ASSERT (SELECT status FROM cancel_conference_registration(ticket.registration_id)) = 'cancelled';
    ASSERT NOT EXISTS (SELECT 1 FROM session_registrations WHERE registration_id = ticket.registration_id);
    ASSERT ticket = (SELECT t FROM tickets t WHERE t.id = ticket.id);
    RAISE NOTICE 'Cancellation removed the booking and preserved the ticket';
END
$$;

ROLLBACK;
