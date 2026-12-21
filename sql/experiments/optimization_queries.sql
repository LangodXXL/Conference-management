\echo Active conference registrations
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, participant_id, status
FROM registrations
WHERE conference_id = :conference_id AND status = 'registered'
ORDER BY id
LIMIT 50;

\echo Ticket sales for one day
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) AS sold_tickets, coalesce(sum(paid_price), 0) AS revenue
FROM tickets
WHERE date >= TIMESTAMP '2090-09-10' AND date < TIMESTAMP '2090-09-11';

\echo Section bookings of a registration
EXPLAIN (ANALYZE, BUFFERS)
SELECT session_id
FROM session_registrations
WHERE registration_id = :registration_id;
