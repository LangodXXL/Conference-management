\set ON_ERROR_STOP on
BEGIN;

CREATE TEMP TABLE registration_batch (
    participant_id bigint NOT NULL CHECK (participant_id > 0),
    conference_id bigint NOT NULL CHECK (conference_id > 0),
    status varchar(20) NOT NULL CHECK (status IN ('registered', 'cancelled', 'attended'))
) ON COMMIT DROP;

\copy registration_batch FROM PSTDIN WITH (FORMAT csv, HEADER MATCH)

INSERT INTO registrations (participant_id, conference_id, status)
SELECT participant_id, conference_id, status
FROM registration_batch
ORDER BY participant_id, conference_id;

COMMIT;
