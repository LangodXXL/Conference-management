SELECT conference_id, conference_name, registration_count, cancelled_count, attended_count,
       round(100.0 * attended_count / nullif(registration_count - cancelled_count, 0), 2) AS attendance_pct
FROM conference_registration_summary
WHERE end_date < (statement_timestamp() AT TIME ZONE 'Europe/Moscow')::date
ORDER BY attendance_pct DESC NULLS LAST, conference_id;
