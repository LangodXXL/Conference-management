\set ON_ERROR_STOP on
\if :{?performance}
    \set dataset performance
    \if :{?conference_count}
    \else
        \set conference_count 500
    \endif
\else
    \set dataset demo
    \set conference_count 5
\endif

BEGIN;

INSERT INTO rooms (name, building, capacity)
VALUES ('Зал генератора', :'dataset', 80) RETURNING id AS room_id
\gset

CREATE TEMP TABLE generated_conferences ON COMMIT DROP AS
WITH inserted AS (
    INSERT INTO conferences (name, start_date, end_date, location, base_price)
    SELECT format('%s · Технологии и исследования %s', :'dataset', n), event_day, event_day,
           CASE WHEN n % 2 = 0 THEN 'Казань' ELSE 'Москва' END, 1000 + n % 20 * 100
    FROM generate_series(1, :'conference_count'::integer) AS series(n)
    CROSS JOIN LATERAL (
        SELECT CASE WHEN n % 5 = 0 THEN DATE '2024-01-01' + n ELSE DATE '2090-01-01' + n END
    ) AS dates(event_day)
    RETURNING id, name, start_date, base_price
)
SELECT id, split_part(name, ' ', -1)::integer AS ordinal, start_date, base_price FROM inserted;

INSERT INTO participants (first_name, last_name, email, organization)
SELECT CASE WHEN n % 2 = 0 THEN 'Анна' ELSE 'Павел' END,
       CASE WHEN n % 2 = 0 THEN 'Соколова' ELSE 'Смирнов' END,
       format('%s-%s-%s@example.test', :'dataset', c.ordinal, n), 'Учебный технопарк'
FROM generated_conferences c CROSS JOIN generate_series(1, 100) AS seats(n);

INSERT INTO registrations (participant_id, conference_id, status)
SELECT p.id, c.id, CASE WHEN n BETWEEN 83 AND 90 THEN 'cancelled'
                        WHEN c.start_date < DATE '2025-01-01' AND n <= 82 THEN 'attended'
                        ELSE 'registered' END
FROM generated_conferences c CROSS JOIN generate_series(1, 100) AS seats(n)
JOIN participants p ON p.email = format('%s-%s-%s@example.test', :'dataset', c.ordinal, n);

CREATE TEMP VIEW generated_attendees AS
SELECT r.id AS registration_id, r.participant_id, r.conference_id, c.start_date, c.base_price,
       split_part(split_part(p.email, '@', 1), '-', 3)::integer AS seat_number
FROM generated_conferences c
JOIN registrations r ON r.conference_id = c.id
JOIN participants p ON p.id = r.participant_id;

ALTER TABLE tickets DISABLE TRIGGER tickets_purchase;

INSERT INTO tickets (registration_id, paid_price, date, paid_type)
SELECT registration_id, base_price + CASE WHEN seat_number IN (1, 2) THEN 500 ELSE 0 END,
       start_date::timestamp - CASE seat_number
           WHEN 1 THEN INTERVAL '24 hours'
           WHEN 2 THEN INTERVAL '1 second'
           WHEN 3 THEN INTERVAL '24 hours 1 second'
           ELSE make_interval(days => 2 + seat_number % 30) END,
       CASE WHEN seat_number % 5 = 0 THEN 'offline' ELSE 'online' END
FROM generated_attendees WHERE seat_number <= 90;

ALTER TABLE tickets ENABLE TRIGGER tickets_purchase;

INSERT INTO sessions (conference_id, room_id, title, start_time, end_time, capacity)
SELECT c.id, :room_id, slot.title, c.start_date + slot.starts_at,
       c.start_date + slot.starts_at + interval '1 hour', slot.capacity
FROM generated_conferences c CROSS JOIN (VALUES
    ('Практическая секция', TIME '10:00', 41),
    ('Исследовательская секция', TIME '11:00', 40)
) AS slot(title, starts_at, capacity);

INSERT INTO reports (session_id, speaker_id, title, duration_minutes)
SELECT s.id, a.participant_id, s.title, 60
FROM sessions s JOIN generated_attendees a ON a.conference_id = s.conference_id
WHERE s.room_id = :room_id AND a.seat_number = extract(hour FROM s.start_time) - 9;

INSERT INTO session_registrations (session_id, registration_id)
SELECT s.id, a.registration_id
FROM sessions s JOIN generated_attendees a ON a.conference_id = s.conference_id
WHERE s.room_id = :room_id AND a.seat_number <= 80
  AND extract(hour FROM s.start_time) = 10 + (a.seat_number - 1) / 40;

DROP VIEW generated_attendees;
CALL refresh_conference_statistics();

COMMIT;
