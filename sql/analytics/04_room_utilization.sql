SELECT r.id AS room_id, r.name, r.building, r.capacity,
       count(s.session_id) AS scheduled_sessions,
       coalesce(sum(s.end_time - s.start_time), interval '0') AS scheduled_duration,
       coalesce(sum(s.booking_count), 0) AS booked_seats,
       round(100.0 * sum(s.booking_count) / nullif(sum(r.capacity::bigint)
                 FILTER (WHERE s.session_id IS NOT NULL), 0), 2) AS room_seat_usage_pct
FROM rooms r
LEFT JOIN session_availability s ON s.room_id = r.id
GROUP BY r.id
ORDER BY room_seat_usage_pct DESC NULLS LAST, r.id;
