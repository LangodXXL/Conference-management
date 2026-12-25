CREATE VIEW conference_registration_summary AS
SELECT c.id AS conference_id,
       c.name AS conference_name,
       c.start_date,
       c.end_date,
       count(r.id) AS registration_count,
       count(r.id) FILTER (WHERE r.status = 'cancelled') AS cancelled_count,
       count(r.id) FILTER (WHERE r.status = 'attended') AS attended_count,
       count(t.id) AS ticket_count,
       coalesce(sum(t.paid_price), 0) AS gross_revenue
FROM conferences c
LEFT JOIN registrations r ON r.conference_id = c.id
LEFT JOIN tickets t ON t.registration_id = r.id
GROUP BY c.id;

CREATE VIEW session_availability AS
SELECT s.id AS session_id,
       s.conference_id,
       s.title,
       s.room_id,
       s.start_time,
       s.end_time,
       s.capacity,
       coalesce(b.booking_count, 0) AS booking_count,
       s.capacity - coalesce(b.booking_count, 0) AS available_seats
FROM sessions s
LEFT JOIN (
    SELECT session_id, count(*) AS booking_count
    FROM session_registrations
    GROUP BY session_id
) b ON b.session_id = s.id;

CREATE PROCEDURE refresh_conference_statistics()
LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp AS $$
    REFRESH MATERIALIZED VIEW conference_statistics;
$$;

REVOKE EXECUTE ON PROCEDURE refresh_conference_statistics() FROM PUBLIC;

CALL refresh_conference_statistics();
