\set ON_ERROR_STOP on
BEGIN;

CREATE TEMP TABLE generation_parameters (
    conference_count integer NOT NULL CHECK (conference_count BETWEEN 1 AND 10000),
    dataset text NOT NULL CHECK (dataset IN ('demo', 'performance'))
) ON COMMIT DROP;

INSERT INTO generation_parameters VALUES (:'conference_count', :'dataset');

INSERT INTO rooms (name, building, capacity)
VALUES ('Зал генератора', :'dataset', 80)
RETURNING id AS room_id
\gset

CREATE TEMP TABLE generated_conferences ON COMMIT DROP AS
SELECT nextval(pg_get_serial_sequence('conferences', 'id')) AS id,
       n AS ordinal,
       CASE WHEN n % 5 = 0 THEN DATE '2024-01-01' + n
            ELSE DATE '2090-01-01' + n END AS event_date,
       (1000 + n % 20 * 100)::numeric(10, 2) AS base_price
FROM generation_parameters p
CROSS JOIN LATERAL generate_series(1, p.conference_count) AS series(n);

INSERT INTO conferences (id, name, start_date, end_date, location, base_price)
OVERRIDING SYSTEM VALUE
SELECT id, format('%s · %s %s', :'dataset',
                  (ARRAY['Разработка ПО', 'Анализ данных', 'Облачные системы'])[1 + ordinal % 3],
                  ordinal),
       event_date, event_date,
       (ARRAY['Москва', 'Казань', 'Санкт-Петербург'])[1 + ordinal % 3], base_price
FROM generated_conferences;

CREATE TEMP TABLE generated_attendees ON COMMIT DROP AS
SELECT nextval(pg_get_serial_sequence('participants', 'id')) AS participant_id,
       nextval(pg_get_serial_sequence('registrations', 'id')) AS registration_id,
       c.id AS conference_id, c.ordinal, n AS seat_number, c.event_date, c.base_price
FROM generated_conferences c
CROSS JOIN generate_series(1, 100) AS series(n);

INSERT INTO participants (id, first_name, last_name, email, organization)
OVERRIDING SYSTEM VALUE
SELECT participant_id,
       (ARRAY['Анна', 'Павел', 'Мария', 'Егор'])[1 + seat_number % 4],
       (ARRAY['Орлов', 'Соколова', 'Смирнов', 'Волкова'])[1 + (seat_number + ordinal) % 4],
       format('%s-%s-%s@example.test', :'dataset', ordinal, seat_number),
       CASE WHEN seat_number % 4 = 0 THEN NULL ELSE 'Учебный технопарк' END
FROM generated_attendees;

INSERT INTO registrations (id, participant_id, conference_id, status)
OVERRIDING SYSTEM VALUE
SELECT registration_id, participant_id, conference_id,
       CASE WHEN seat_number BETWEEN 83 AND 90 THEN 'cancelled'
            WHEN event_date < DATE '2025-01-01' AND seat_number <= 82 THEN 'attended'
            ELSE 'registered' END
FROM generated_attendees;

-- Historical fixture purchases use their stored timestamps and amounts.
SELECT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'tickets'::regclass AND tgname = 'tickets_purchase' AND tgenabled = 'O'
) AS suspend_ticket_purchase
\gset
\if :suspend_ticket_purchase
    ALTER TABLE tickets DISABLE TRIGGER tickets_purchase;
\endif

INSERT INTO tickets (registration_id, paid_price, date, paid_type)
SELECT registration_id,
       base_price + CASE WHEN seat_number IN (1, 2) THEN 500 ELSE 0 END,
       event_date::timestamp - CASE seat_number
           WHEN 1 THEN INTERVAL '24 hours'
           WHEN 2 THEN INTERVAL '1 second'
           WHEN 3 THEN INTERVAL '24 hours 1 second'
           ELSE make_interval(days => 2 + seat_number % 30) END,
       CASE WHEN seat_number % 5 = 0 THEN 'offline' ELSE 'online' END
FROM generated_attendees
WHERE seat_number <= 90;

\if :suspend_ticket_purchase
    ALTER TABLE tickets ENABLE TRIGGER tickets_purchase;
\endif

CREATE TEMP TABLE generated_sessions ON COMMIT DROP AS
SELECT nextval(pg_get_serial_sequence('sessions', 'id')) AS id,
       c.id AS conference_id, c.event_date, series.slot
FROM generated_conferences c
CROSS JOIN generate_series(1, 2) AS series(slot);

INSERT INTO sessions (id, conference_id, room_id, title, start_time, end_time, capacity)
OVERRIDING SYSTEM VALUE
SELECT id, conference_id, :room_id,
       CASE slot WHEN 1 THEN 'Практическая секция' ELSE 'Исследовательская секция' END,
       event_date + CASE slot WHEN 1 THEN TIME '10:00' ELSE TIME '11:00' END,
       event_date + CASE slot WHEN 1 THEN TIME '11:00' ELSE TIME '12:00' END,
       CASE slot WHEN 1 THEN 41 ELSE 40 END
FROM generated_sessions;

INSERT INTO reports (session_id, speaker_id, title, duration_minutes)
SELECT s.id, a.participant_id,
       CASE s.slot WHEN 1 THEN 'Разбор практического кейса' ELSE 'Методы исследования' END, 60
FROM generated_sessions s
JOIN generated_attendees a ON a.conference_id = s.conference_id AND a.seat_number = s.slot;

INSERT INTO session_registrations (session_id, registration_id)
SELECT s.id, a.registration_id
FROM generated_sessions s
JOIN generated_attendees a
    ON a.conference_id = s.conference_id AND a.seat_number BETWEEN 1 AND 80
    AND s.slot = 1 + (a.seat_number - 1) / 40;

COMMIT;
