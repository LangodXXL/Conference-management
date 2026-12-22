SELECT p.id AS speaker_id, p.first_name, p.last_name,
       count(DISTINCT s.conference_id) AS conferences_spoken_at,
       count(*) AS reports_count
FROM participants p
JOIN reports r ON r.speaker_id = p.id
JOIN sessions s ON s.id = r.session_id
GROUP BY p.id
HAVING count(DISTINCT s.conference_id) >= 2
ORDER BY conferences_spoken_at DESC, speaker_id;
