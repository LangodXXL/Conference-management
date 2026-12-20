SELECT r.id AS registration_id, c.id AS conference_id, c.name AS conference_name,
       p.id AS participant_id, p.first_name, p.last_name, p.email
FROM registrations r
JOIN conferences c ON c.id = r.conference_id
JOIN participants p ON p.id = r.participant_id
WHERE r.status = 'registered'
  AND c.start_date > (statement_timestamp() AT TIME ZONE 'Europe/Moscow')::date
  AND EXISTS (SELECT 1 FROM tickets t WHERE t.registration_id = r.id)
  AND EXISTS (SELECT 1 FROM session_availability s WHERE s.conference_id = c.id AND s.available_seats > 0)
  AND NOT EXISTS (SELECT 1 FROM session_registrations b WHERE b.registration_id = r.id)
ORDER BY c.start_date, c.id, r.id;
