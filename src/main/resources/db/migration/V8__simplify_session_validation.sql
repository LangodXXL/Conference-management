DROP TRIGGER sessions_room_capacity ON sessions;
DROP TRIGGER rooms_session_capacity ON rooms;
DROP TRIGGER reports_session_duration ON reports;
DROP TRIGGER sessions_report_duration ON sessions;

DROP FUNCTION enforce_session_room_capacity();
DROP FUNCTION enforce_report_duration();
DROP FUNCTION check_session_report_duration(bigint);
