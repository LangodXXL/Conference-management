\set ON_ERROR_STOP on
BEGIN;

CREATE TEMP TABLE registration_batch (
    row_number bigint GENERATED ALWAYS AS IDENTITY,
    participant_id bigint NOT NULL CHECK (participant_id > 0),
    conference_id bigint NOT NULL CHECK (conference_id > 0),
    status varchar(20) NOT NULL CHECK (status IN ('registered', 'cancelled', 'attended'))
) ON COMMIT DROP;

\copy registration_batch (participant_id, conference_id, status) FROM PSTDIN WITH (FORMAT csv, HEADER MATCH)

DO $$
DECLARE
    bad_row bigint;
BEGIN
    SELECT min(b.row_number) INTO bad_row
    FROM registration_batch b
    LEFT JOIN participants p ON p.id = b.participant_id
    LEFT JOIN conferences c ON c.id = b.conference_id
    WHERE p.id IS NULL OR c.id IS NULL;

    IF bad_row IS NOT NULL THEN
        RAISE EXCEPTION 'Registration batch row %: unknown participant or conference', bad_row
            USING ERRCODE = 'foreign_key_violation';
    END IF;

    SELECT min(first_row) INTO bad_row
    FROM (
        SELECT min(row_number) AS first_row
        FROM registration_batch
        GROUP BY participant_id, conference_id
        HAVING count(*) > 1
    ) AS duplicates;

    IF bad_row IS NOT NULL THEN
        RAISE EXCEPTION 'Registration batch row %: repeated participant and conference in input', bad_row
            USING ERRCODE = 'unique_violation';
    END IF;

    SELECT min(b.row_number) INTO bad_row
    FROM registration_batch b
    JOIN registrations r USING (participant_id, conference_id);

    IF bad_row IS NOT NULL THEN
        RAISE EXCEPTION 'Registration batch row %: registration already exists', bad_row
            USING ERRCODE = 'unique_violation';
    END IF;
END
$$;

INSERT INTO registrations (participant_id, conference_id, status)
SELECT participant_id, conference_id, status
FROM registration_batch
ORDER BY participant_id, conference_id;

COMMIT;
