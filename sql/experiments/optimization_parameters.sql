SELECT r.conference_id, r.id AS registration_id
FROM registrations r
JOIN participants p ON p.id = r.participant_id
WHERE p.email = 'performance-251-1@example.test'
\gset
