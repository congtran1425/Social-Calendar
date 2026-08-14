\set ON_ERROR_STOP on

-- Run this file while connected to the default `postgres` database.
-- The migration is deliberately run in a separate psql command so the client
-- prompts for the database password only once per command.
SELECT 'CREATE DATABASE social_calendar'
WHERE NOT EXISTS (
  SELECT FROM pg_database WHERE datname = 'social_calendar'
);
\gexec
