#!/bin/sh
set -eu

psql -X --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -v ON_ERROR_STOP=1 -f /setup/create-app-role.sql
psql -X --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -v ON_ERROR_STOP=1 <<'SQL'
\getenv migrator_password DB_PASSWORD
\getenv application_password APP_DB_PASSWORD
\getenv database_name POSTGRES_DB
CREATE ROLE conference_migrator LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT PASSWORD :'migrator_password';
ALTER DATABASE :"database_name" OWNER TO conference_migrator;
ALTER ROLE conference_app PASSWORD :'application_password';
SQL
