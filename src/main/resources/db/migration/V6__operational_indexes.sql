CREATE INDEX registrations_conference_status_id_idx
    ON registrations (conference_id, status, id);

CREATE INDEX tickets_date_idx
    ON tickets (date);

CREATE INDEX session_registrations_registration_id_idx
    ON session_registrations (registration_id);
