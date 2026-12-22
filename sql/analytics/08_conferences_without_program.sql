SELECT c.id AS conference_id, c.name, c.start_date
FROM conferences c
WHERE NOT EXISTS (
    SELECT 1 FROM sessions s
    JOIN reports r ON r.session_id = s.id
    WHERE s.conference_id = c.id
)
ORDER BY c.start_date, c.id;
