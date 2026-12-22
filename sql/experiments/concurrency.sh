#!/usr/bin/env bash
set -euo pipefail

output=$(mktemp -d)
schema="conference_booking_experiment_$$"
clients=()
schema_created=false

sql() {
    psql -X -qAt -v ON_ERROR_STOP=1 "$@"
}

cleanup() {
    local status=$?
    for pid in "${clients[@]}"; do
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    done
    if [[ $schema_created == true ]]; then
        sql -c "DROP SCHEMA $schema CASCADE" >/dev/null 2>&1 || true
    fi
    if (( status == 0 )); then
        rm -r -- "$output"
    else
        printf 'Client logs: %s\n' "$output" >&2
    fi
}
trap cleanup EXIT

wait_for() {
    for ((attempt = 0; attempt < 150; attempt++)); do
        if "$@"; then return 0; fi
        sleep 0.1
    done
    printf 'Timed out waiting for %s\n' "$*" >&2
    return 1
}

seen() {
    grep -Fqx -- "$2" "$output/$1.log"
}

second_client_is_blocked() {
    [[ $(sql -c "SELECT EXISTS (
        SELECT 1 FROM pg_stat_activity waiting
        JOIN pg_stat_activity holding ON holding.application_name = '${schema}_a'
        WHERE waiting.application_name = '${schema}_b'
          AND holding.pid = ANY(pg_blocking_pids(waiting.pid))
    )") == t ]]
}

if ! IFS='|' read -r session_id first_registration second_registration capacity < <(sql -c "
    SELECT s.session_id, first_reg.id, second_reg.id, s.capacity
    FROM session_availability s
    JOIN registrations first_reg ON first_reg.conference_id = s.conference_id
    JOIN participants first_person ON first_person.id = first_reg.participant_id
    JOIN registrations second_reg ON second_reg.conference_id = s.conference_id
    JOIN participants second_person ON second_person.id = second_reg.participant_id
    WHERE first_person.email = 'demo-1-81@example.test'
      AND second_person.email = 'demo-1-82@example.test'
      AND s.title = 'Практическая секция'
      AND s.available_seats = 1
      AND NOT EXISTS (
          SELECT 1 FROM session_registrations b WHERE b.session_id = s.session_id
            AND b.registration_id IN (first_reg.id, second_reg.id)
      )"); then
    printf '%s\n' 'Load the demo data with one free place in the first practical session' >&2
    exit 1
fi

sql -c "CREATE SCHEMA $schema; CREATE TABLE $schema.bookings (attendee integer PRIMARY KEY)"
schema_created=true
mkfifo "$output/a.in" "$output/b.in"
for client in a b; do
    PGAPPNAME="${schema}_$client" psql -X -qAt -v ON_ERROR_STOP=1 <"$output/$client.in" >"$output/$client.log" 2>&1 &
    clients+=("$!")
done
exec {writer_a}>"$output/a.in"
exec {writer_b}>"$output/b.in"

for writer in "$writer_a" "$writer_b"; do
    cat >&"$writer" <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT count(*) < 1 AS available FROM $schema.bookings
\gset
\echo observed_available :available
SQL
done
wait_for seen a 'observed_available t'
wait_for seen b 'observed_available t'
printf '%s\n' "INSERT INTO $schema.bookings VALUES (1);" 'COMMIT;' '\echo anomaly_committed' >&"$writer_a"
wait_for seen a anomaly_committed
printf '%s\n' "INSERT INTO $schema.bookings VALUES (2);" 'COMMIT;' '\echo anomaly_committed' >&"$writer_b"
wait_for seen b anomaly_committed
test "$(sql -c "SELECT count(*) FROM $schema.bookings")" = 2
printf '%s\n' 'Isolated anomaly: both clients saw one seat and committed two bookings'

cat >&"$writer_a" <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT registration_id FROM book_session($session_id, $first_registration);
\echo booked_a
SQL
wait_for seen a booked_a
cat >&"$writer_b" <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '20s';
\set VERBOSITY verbose
\set ON_ERROR_STOP off
SELECT registration_id FROM book_session($session_id, $second_registration);
\echo booking_result :SQLSTATE
\set ON_ERROR_STOP on
ROLLBACK;
\echo rolled_back_b
SQL
wait_for second_client_is_blocked
printf '%s\n' 'COMMIT;' >&"$writer_a"
wait_for seen b 'booking_result 23514'
wait_for seen b rolled_back_b
grep -Fq 'session_booking_capacity' "$output/b.log"
test "$(sql -c "SELECT count(*) FROM session_registrations WHERE session_id = $session_id")" = "$capacity"
test "$(sql -c "SELECT registration_id FROM session_registrations
    WHERE session_id = $session_id AND registration_id IN ($first_registration, $second_registration)")" = "$first_registration"

printf '%s\n' '\q' >&"$writer_a"
printf '%s\n' '\q' >&"$writer_b"
wait "${clients[@]}"
clients=()
sql -c "DELETE FROM session_registrations WHERE session_id = $session_id AND registration_id = $first_registration"
printf '%s\n' 'Protected booking: B waited, received SQLSTATE 23514 and rolled back. Only A took the last seat.'
