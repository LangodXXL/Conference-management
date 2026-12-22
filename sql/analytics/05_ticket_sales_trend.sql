SELECT r.conference_id, t.date::date AS sales_date,
       count(*) AS tickets_sold, sum(t.paid_price) AS daily_revenue
FROM tickets t
JOIN registrations r ON r.id = t.registration_id
GROUP BY r.conference_id, t.date::date
ORDER BY r.conference_id, sales_date;
