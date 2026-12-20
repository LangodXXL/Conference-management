ALTER TABLE registrations
    ALTER COLUMN participant_id TYPE bigint,
    ALTER COLUMN conference_id TYPE bigint;

ALTER TABLE conferences ADD COLUMN base_price numeric(10, 2);
UPDATE conferences c
SET base_price = coalesce((
    SELECT min(t.paid_price)
    FROM tickets t
    WHERE t.conference_id = c.id
), 1000.00);
ALTER TABLE conferences
    ALTER COLUMN base_price SET NOT NULL,
    ADD CONSTRAINT chk_base_price CHECK (base_price > 0 AND base_price <> 'NaN');

ALTER TABLE sessions ADD COLUMN capacity integer;
UPDATE sessions s SET capacity = r.capacity FROM rooms r WHERE r.id = s.room_id;
ALTER TABLE sessions
    ALTER COLUMN capacity SET NOT NULL,
    ADD CONSTRAINT chk_session_capacity CHECK (capacity > 0);

UPDATE sessions s
SET end_time = TIMESTAMP '2026-11-10 14:35:00'
WHERE s.id = 2
  AND s.start_time = TIMESTAMP '2026-11-10 12:00:00'
  AND s.end_time = TIMESTAMP '2026-11-10 14:00:00'
  AND (SELECT sum(r.duration_minutes) FROM reports r WHERE r.session_id = s.id) = 155
  AND NOT EXISTS (
      SELECT 1 FROM sessions other
      WHERE other.room_id = s.room_id AND other.id <> s.id
        AND other.start_time < TIMESTAMP '2026-11-10 14:35:00'
        AND other.end_time > s.end_time
  );

INSERT INTO registrations (participant_id, conference_id)
SELECT DISTINCT t.participant_id, t.conference_id
FROM tickets t
WHERE NOT EXISTS (
    SELECT 1 FROM registrations r
    WHERE (r.participant_id, r.conference_id) = (t.participant_id, t.conference_id)
)
ORDER BY t.participant_id, t.conference_id;

ALTER TABLE tickets ADD COLUMN registration_id bigint;
UPDATE tickets t
SET registration_id = r.id
FROM registrations r
WHERE (t.participant_id, t.conference_id) = (r.participant_id, r.conference_id);
ALTER TABLE tickets
    ALTER COLUMN registration_id SET NOT NULL,
    ADD CONSTRAINT uq_ticket_registration UNIQUE (registration_id),
    ADD CONSTRAINT fk_ticket_registration FOREIGN KEY (registration_id)
        REFERENCES registrations (id) ON DELETE RESTRICT,
    ADD CONSTRAINT chk_paid_price_finite CHECK (paid_price <> 'NaN'),
    DROP COLUMN participant_id,
    DROP COLUMN conference_id;

CREATE TABLE session_registrations (
    session_id bigint NOT NULL REFERENCES sessions (id) ON DELETE CASCADE,
    registration_id bigint NOT NULL REFERENCES registrations (id) ON DELETE RESTRICT,
    PRIMARY KEY (session_id, registration_id)
);
