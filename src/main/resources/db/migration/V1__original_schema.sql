CREATE TABLE conferences (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name varchar(200) NOT NULL,
    description text,
    start_date date NOT NULL,
    end_date date NOT NULL,
    location varchar(200) NOT NULL,
    CONSTRAINT chk_conference_dates CHECK (end_date >= start_date)
);

CREATE TABLE participants (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name varchar(30) NOT NULL,
    last_name varchar(40) NOT NULL,
    email varchar(100) NOT NULL,
    organization varchar(50),
    CONSTRAINT chk_email CHECK (position('@' IN email) > 1),
    CONSTRAINT uq_email UNIQUE (email)
);

CREATE TABLE rooms (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name varchar(100) NOT NULL,
    building varchar(100) NOT NULL,
    capacity integer NOT NULL,
    CONSTRAINT chk_capacity CHECK (capacity > 0),
    CONSTRAINT uq_name_building UNIQUE (name, building)
);

CREATE TABLE registrations (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    participant_id integer NOT NULL,
    conference_id integer NOT NULL,
    status varchar(20) NOT NULL DEFAULT 'registered',
    CONSTRAINT chk_registration_status CHECK (status IN ('registered', 'cancelled', 'attended')),
    CONSTRAINT uq_registration UNIQUE (participant_id, conference_id),
    CONSTRAINT relation_participant_conference FOREIGN KEY (participant_id)
        REFERENCES participants (id) ON DELETE CASCADE,
    CONSTRAINT relation_conferece_participant FOREIGN KEY (conference_id)
        REFERENCES conferences (id) ON DELETE CASCADE
);

CREATE TABLE sessions (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    conference_id bigint NOT NULL,
    room_id bigint NOT NULL,
    title varchar(200) NOT NULL,
    start_time timestamp NOT NULL,
    end_time timestamp NOT NULL,
    CONSTRAINT chk_session_time CHECK (end_time > start_time),
    CONSTRAINT fk_session_conference FOREIGN KEY (conference_id)
        REFERENCES conferences (id) ON DELETE CASCADE,
    CONSTRAINT fk_session_room FOREIGN KEY (room_id)
        REFERENCES rooms (id) ON DELETE RESTRICT
);

CREATE TABLE reports (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    session_id bigint NOT NULL,
    speaker_id bigint NOT NULL,
    title varchar(200) NOT NULL,
    description text,
    duration_minutes integer NOT NULL,
    CONSTRAINT chk_report_duration CHECK (duration_minutes > 0),
    CONSTRAINT fk_report_session FOREIGN KEY (session_id)
        REFERENCES sessions (id) ON DELETE CASCADE,
    CONSTRAINT fk_report_speaker FOREIGN KEY (speaker_id)
        REFERENCES participants (id) ON DELETE RESTRICT
);

CREATE TABLE tickets (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    paid_price numeric(10, 2) NOT NULL,
    date timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
    paid_type varchar(10) NOT NULL,
    participant_id bigint NOT NULL,
    conference_id bigint NOT NULL,
    CONSTRAINT chk_paid_price CHECK (paid_price > 0),
    CONSTRAINT chk_paid_type CHECK (paid_type IN ('online', 'offline')),
    CONSTRAINT fk_participant_id FOREIGN KEY (participant_id)
        REFERENCES participants (id) ON DELETE RESTRICT,
    CONSTRAINT fk_conference_id FOREIGN KEY (conference_id)
        REFERENCES conferences (id) ON DELETE RESTRICT
);

CREATE MATERIALIZED VIEW conference_statistics AS
SELECT c.id AS conference_id,
       c.name AS conference_name,
       count(r.id) AS reports_count,
       coalesce(sum(r.duration_minutes), 0) AS total_duration
FROM conferences c
LEFT JOIN sessions s ON s.conference_id = c.id
LEFT JOIN reports r ON r.session_id = s.id
GROUP BY c.id, c.name;
