\set ON_ERROR_STOP on
BEGIN;
SET LOCAL plpgsql.check_asserts = on;

CREATE FUNCTION pg_temp.reject_cancellation()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'Test cancellation failure' USING ERRCODE = 'P0002';
END
$$;

CREATE TRIGGER test_cancel_failure BEFORE UPDATE OF status ON registrations
FOR EACH ROW WHEN (NEW.status = 'cancelled') EXECUTE FUNCTION pg_temp.reject_cancellation();

DO $$
DECLARE
    participant_key bigint := (SELECT id FROM participants WHERE email = 'demo-1-91@example.test');
    future_key bigint := (SELECT conference_id FROM registrations WHERE participant_id = participant_key);
    past_key bigint := (SELECT id FROM conferences WHERE name LIKE 'demo · % 5');
    session_key bigint := (SELECT session_id FROM session_availability
                           WHERE conference_id = future_key AND available_seats = 1);
    ticket tickets;
    failure_constraint text;
BEGIN
    SELECT * INTO STRICT ticket FROM register_with_ticket(participant_key, future_key, 'online');
    ASSERT ticket.paid_price = 1100;
    PERFORM book_session(session_key, ticket.registration_id);
    RAISE NOTICE 'Purchase and booking succeeded';

    BEGIN
        PERFORM register_with_ticket(participant_key, past_key, 'online');
        RAISE EXCEPTION 'Late purchase unexpectedly succeeded';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS failure_constraint = CONSTRAINT_NAME;
        ASSERT failure_constraint = 'ticket_sales_closed';
    END;
    ASSERT NOT EXISTS (SELECT 1 FROM registrations
                       WHERE participant_id = participant_key AND conference_id = past_key);
    RAISE NOTICE 'Late purchase rolled back its new registration';

    BEGIN
        PERFORM cancel_conference_registration(ticket.registration_id);
        RAISE EXCEPTION 'Cancellation unexpectedly succeeded';
    EXCEPTION WHEN no_data_found THEN
        ASSERT SQLERRM = 'Test cancellation failure';
    END;
    ASSERT (SELECT status FROM registrations WHERE id = ticket.registration_id) = 'registered';
    ASSERT EXISTS (SELECT 1 FROM session_registrations WHERE registration_id = ticket.registration_id);
    RAISE NOTICE 'Failed cancellation restored the booking';

    DROP TRIGGER test_cancel_failure ON registrations;
    ASSERT (SELECT status FROM cancel_conference_registration(ticket.registration_id)) = 'cancelled';
    ASSERT NOT EXISTS (SELECT 1 FROM session_registrations WHERE registration_id = ticket.registration_id);
    ASSERT ticket = (SELECT t FROM tickets t WHERE t.id = ticket.id);
    RAISE NOTICE 'Cancellation removed the booking and preserved the ticket';
END
$$;

ROLLBACK;
