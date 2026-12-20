WITH daily_sales AS (
    SELECT r.conference_id, t.date::date AS sales_date,
           count(*) AS tickets_sold, sum(t.paid_price) AS daily_revenue
    FROM tickets t
    JOIN registrations r ON r.id = t.registration_id
    GROUP BY r.conference_id, t.date::date
),
sales_days AS (
    SELECT conference_id, min(sales_date) AS first_day, max(sales_date) AS last_day
    FROM daily_sales
    GROUP BY conference_id
),
calendar AS (
    SELECT d.conference_id, d.first_day + offsets.days AS sales_date
    FROM sales_days d
    CROSS JOIN LATERAL generate_series(0, d.last_day - d.first_day) AS offsets(days)
),
totals AS (
    SELECT c.conference_id, c.sales_date,
           coalesce(s.tickets_sold, 0) AS tickets_sold,
           coalesce(s.daily_revenue, 0) AS daily_revenue
    FROM calendar c
    LEFT JOIN daily_sales s USING (conference_id, sales_date)
)
SELECT conference_id, sales_date, tickets_sold, daily_revenue,
       tickets_sold - lag(tickets_sold) OVER sales_order AS daily_ticket_change,
       sum(daily_revenue) OVER sales_order AS cumulative_revenue
FROM totals
WINDOW sales_order AS (PARTITION BY conference_id ORDER BY sales_date)
ORDER BY conference_id, sales_date;
