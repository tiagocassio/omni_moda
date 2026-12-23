#!/bin/bash
# Creates the non-superuser roles used by the application and by WuzAPI.
# The Rails role is deliberately NOT a superuser and has NOBYPASSRLS so
# Row-Level Security is always enforced, including inside migrations and tests.
set -euo pipefail

: "${APP_DB_USER:=omni_moda_app}"
: "${APP_DB_PASSWORD:=${OMNI_MODA_DATABASE_PASSWORD:-omni_moda_app}}"
: "${WUZAPI_DB_USER:=wuzapi}"
: "${WUZAPI_DB_PASSWORD:=wuzapi}"
: "${WUZAPI_DB_NAME:=wuzapi}"

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-SQL
  DO \$\$
  BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = '${APP_DB_USER}') THEN
      CREATE ROLE ${APP_DB_USER} LOGIN CREATEDB NOSUPERUSER NOBYPASSRLS PASSWORD '${APP_DB_PASSWORD}';
    END IF;

    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = '${WUZAPI_DB_USER}') THEN
      CREATE ROLE ${WUZAPI_DB_USER} LOGIN NOSUPERUSER NOBYPASSRLS PASSWORD '${WUZAPI_DB_PASSWORD}';
    END IF;
  END
  \$\$;
SQL

if ! psql -tAc "SELECT 1 FROM pg_database WHERE datname = '${WUZAPI_DB_NAME}'" \
  --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" | grep -q 1; then
  psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
    -c "CREATE DATABASE ${WUZAPI_DB_NAME} OWNER ${WUZAPI_DB_USER}"
fi
