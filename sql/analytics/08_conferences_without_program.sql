SELECT c.id AS conference_id, c.name, c.start_date,
       stats.reports_count, stats.total_duration
FROM conferences c
JOIN conference_statistics stats ON stats.conference_id = c.id
WHERE c.start_date > (statement_timestamp() AT TIME ZONE 'Europe/Moscow')::date
  AND stats.reports_count = 0
ORDER BY c.start_date, c.id;
