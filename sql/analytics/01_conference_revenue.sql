WITH sales_by_conference AS (
    SELECT r.conference_id,
           count(*) AS sold_tickets,
           sum(t.paid_price) AS gross_revenue,
           coalesce(sum(t.paid_price) FILTER (WHERE r.status = 'cancelled'), 0) AS cancelled_revenue
    FROM tickets t
    JOIN registrations r ON r.id = t.registration_id
    GROUP BY r.conference_id
),
conference_totals AS (
    SELECT c.id AS conference_id, c.name, c.start_date,
           coalesce(s.sold_tickets, 0) AS sold_tickets,
           coalesce(s.gross_revenue, 0) AS gross_revenue,
           coalesce(s.cancelled_revenue, 0) AS cancelled_revenue
    FROM conferences c
    LEFT JOIN sales_by_conference s ON s.conference_id = c.id
)
SELECT *,
       dense_rank() OVER (ORDER BY gross_revenue DESC) AS revenue_rank,
       round(100 * gross_revenue / nullif(sum(gross_revenue) OVER (), 0), 2) AS revenue_share_pct
FROM conference_totals
ORDER BY revenue_rank, conference_id;
