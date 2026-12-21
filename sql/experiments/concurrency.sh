#!/usr/bin/env bash
set -euo pipefail

output=$(mktemp -d)
schema="conference_booking_experiment_$$"
client_a=
client_b=
schema_created=false

sql() {
    psql -X -qAt -v ON_ERROR_STOP=1 "$@"
}

cleanup() {
    local status=$?
    trap - EXIT
    if [[ -n $client_a ]]; then kill "$client_a" 2>/dev/null || true; fi
    if [[ -n $client_b ]]; then kill "$client_b" 2>/dev/null || true; fi
    if [[ $schema_created == true ]]; then
        sql -c "DROP SCHEMA $schema CASCADE" >/dev/null 2>&1 || true
    fi
    if (( status == 0 )); then
        rm -r -- "$output"
    else
        printf 'Client logs: %s\n' "$output" >&2
    fi
    exit "$status"
}
trap cleanup EXIT

start_clients() {
    run_dir="$output/$1"
    mkdir "$run_dir"
    mkfifo "$run_dir/a.in" "$run_dir/b.in"
    PGAPPNAME="${schema}_a" sql <"$run_dir/a.in" >"$run_dir/a.log" 2>&1 &
    client_a=$!
    PGAPPNAME="${schema}_b" sql <"$run_dir/b.in" >"$run_dir/b.log" 2>&1 &
    client_b=$!
    exec {writer_a}>"$run_dir/a.in"
    exec {writer_b}>"$run_dir/b.in"
}

stop_clients() {
    printf '%s\n' '\q' >&"$writer_a"
    printf '%s\n' '\q' >&"$writer_b"
    exec {writer_a}>&-
    exec {writer_b}>&-
    wait "$client_a"
    wait "$client_b"
    client_a=
    client_b=
}

await_output() {
    local client=$1 marker=$2
    for ((attempt = 0; attempt < 150; attempt++)); do
        if grep -Fqx -- "$marker" "$run_dir/$client.log"; then return; fi
        sleep 0.1
    done
    cat "$run_dir/$client.log" >&2
    return 1
}

await_block() {
    for ((attempt = 0; attempt < 100; attempt++)); do
        if [[ $(sql -c "SELECT EXISTS (
            SELECT 1 FROM pg_stat_activity waiting
            JOIN pg_stat_activity holding ON holding.application_name = '${schema}_a'
            WHERE waiting.application_name = '${schema}_b'
              AND holding.pid = ANY(pg_blocking_pids(waiting.pid))
        )") == t ]]; then
            return
        fi
        sleep 0.1
    done
    printf 'Client B did not wait for client A\n' >&2
    return 1
}

sql -c "CREATE SCHEMA $schema"
schema_created=true
sql -c "CREATE TABLE $schema.bookings (attendee integer PRIMARY KEY)"
start_clients anomaly
for writer in "$writer_a" "$writer_b"; do
    cat >&"$writer" <<SQL
BEGIN;
SELECT count(*) < 1 AS available FROM $schema.bookings
\gset
\echo observed_available :available
SQL
done
await_output a 'observed_available t'
await_output b 'observed_available t'
printf '%s\n' "INSERT INTO $schema.bookings VALUES (1);" 'COMMIT;' '\echo committed_a' >&"$writer_a"
await_output a committed_a
printf '%s\n' "INSERT INTO $schema.bookings VALUES (2);" 'COMMIT;' '\echo committed_b' >&"$writer_b"
await_output b committed_b
test "$(sql -c "SELECT count(*) FROM $schema.bookings")" = 2
printf '%s\n' 'Isolated anomaly: both clients saw one seat, then committed two reservations'
stop_clients

check_booking() {
    local isolation=$1 ordinal=$2 expected=$3
    local session_key first_registration second_registration occupied capacity
    IFS='|' read -r session_key first_registration second_registration occupied capacity < <(sql -c "
        SELECT s.session_id, first_reg.id, second_reg.id, s.booking_count, s.capacity
        FROM session_availability s
        JOIN registrations first_reg ON first_reg.conference_id = s.conference_id
        JOIN participants p ON p.id = first_reg.participant_id AND p.email = 'demo-$ordinal-81@example.test'
        JOIN registrations second_reg ON second_reg.conference_id = s.conference_id
        JOIN participants q ON q.id = second_reg.participant_id AND q.email = 'demo-$ordinal-82@example.test'
        WHERE s.title = 'Практическая секция'")
    [[ $occupied == 40 && $capacity == 41 ]]
    start_clients "booking-$ordinal"

    cat >&"$writer_a" <<SQL
BEGIN;
SELECT registration_id FROM book_session($session_key, $first_registration);
\echo booked_a
SQL
    await_output a booked_a
    cat >&"$writer_b" <<SQL
\set VERBOSITY verbose
\set ON_ERROR_STOP off
BEGIN ISOLATION LEVEL $isolation;
SET LOCAL lock_timeout = '20s';
SELECT registration_id FROM book_session($session_key, $second_registration);
\echo booking_result :SQLSTATE
ROLLBACK;
SQL
    await_block
    printf '%s\n' 'COMMIT;' '\echo committed_a' >&"$writer_a"
    await_output a committed_a
    await_output b "booking_result $expected"

    if [[ $expected == 40001 ]]; then
        cat >&"$writer_b" <<SQL
BEGIN;
SELECT registration_id FROM book_session($session_key, $second_registration);
\echo retry_result :SQLSTATE
ROLLBACK;
SQL
        await_output b 'retry_result 23514'
    fi
    grep -Fq 'session_booking_capacity' "$run_dir/b.log"
    test "$(sql -c "SELECT count(*) FROM session_registrations WHERE session_id = $session_key")" = 41
    test "$(sql -c "SELECT registration_id FROM session_registrations
        WHERE session_id = $session_key AND registration_id IN ($first_registration, $second_registration)")" = "$first_registration"
    stop_clients
    sql -c "DELETE FROM session_registrations WHERE session_id = $session_key AND registration_id = $first_registration"
    printf '%s: B waited for A and returned %s. Exactly one seat was taken.\n' "$isolation" "$expected"
}

check_booking 'READ COMMITTED' 1 23514
check_booking 'REPEATABLE READ' 2 40001
printf '%s\n' 'A new transaction after SQLSTATE 40001 returned the full-session error 23514'

check_cancellation_conflict() {
    local session_key registration_key
    IFS='|' read -r session_key registration_key < <(sql -c "
        SELECT s.id, r.id FROM sessions s
        JOIN registrations r ON r.conference_id = s.conference_id
        JOIN participants p ON p.id = r.participant_id
        WHERE s.title = 'Практическая секция' AND p.email = 'demo-3-81@example.test'")
    start_clients cancellation
    cat >&"$writer_a" <<SQL
BEGIN;
SELECT registration_id FROM book_session($session_key, $registration_key);
\echo booked_a
SQL
    await_output a booked_a
    cat >&"$writer_b" <<SQL
\set ON_ERROR_STOP off
BEGIN ISOLATION LEVEL REPEATABLE READ;
SET LOCAL lock_timeout = '20s';
SELECT status FROM cancel_conference_registration($registration_key);
\echo cancellation_result :SQLSTATE
ROLLBACK;
SQL
    await_block
    printf '%s\n' 'COMMIT;' '\echo committed_a' >&"$writer_a"
    await_output a committed_a
    await_output b 'cancellation_result 40001'
    test "$(sql -c "SELECT r.status FROM registrations r
        JOIN session_registrations b ON b.registration_id = r.id
        WHERE r.id = $registration_key AND b.session_id = $session_key")" = registered
    stop_clients
    sql -c "DELETE FROM session_registrations WHERE session_id = $session_key AND registration_id = $registration_key"
    printf '%s\n' 'Concurrent cancellation with an older snapshot returned 40001; the booking and registration remained consistent'
}

check_cancellation_conflict
