WITH speaker_totals AS (
    SELECT speaker.id AS speaker_id, speaker.first_name, speaker.last_name,
           count(DISTINCT s.conference_id) AS conferences_spoken_at,
           count(*) AS reports_count, sum(r.duration_minutes) AS minutes_presented
    FROM participants speaker
    JOIN reports r ON r.speaker_id = speaker.id
    JOIN sessions s ON s.id = r.session_id
    GROUP BY speaker.id
    HAVING count(DISTINCT s.conference_id) >= 2
)
SELECT *,
       dense_rank() OVER (ORDER BY conferences_spoken_at DESC, minutes_presented DESC) AS speaker_rank
FROM speaker_totals
ORDER BY speaker_rank, speaker_id;
