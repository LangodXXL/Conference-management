WITH occupancy AS (
    SELECT s.*,
           round(100.0 * s.booking_count / s.capacity, 2) AS occupancy_pct
    FROM session_availability s
),
ranked AS (
    SELECT *,
           dense_rank() OVER (PARTITION BY conference_id ORDER BY booking_count::numeric / capacity DESC)
               AS occupancy_rank,
           sum(booking_count) OVER (PARTITION BY conference_id) AS conference_bookings
    FROM occupancy
)
SELECT c.name AS conference_name, r.session_id, r.title, r.booking_count,
       r.available_seats, r.occupancy_pct, r.occupancy_rank,
       round(100.0 * r.booking_count / nullif(r.conference_bookings, 0), 2) AS booking_share_pct
FROM ranked r
JOIN conferences c ON c.id = r.conference_id
ORDER BY r.conference_id, r.occupancy_rank, r.session_id;
