\set ON_ERROR_STOP on

DO $$
DECLARE
  expected_tables TEXT[] := ARRAY[
    'users',
    'calendars',
    'events',
    'event_recurrences',
    'connections',
    'calendar_access',
    'event_participants',
    'notifications'
  ];
  missing_tables TEXT[];
BEGIN
  SELECT array_agg(e.table_name)
  INTO missing_tables
  FROM unnest(expected_tables) AS e(table_name)
  WHERE NOT EXISTS (
    SELECT 1
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_name = e.table_name
  );

  IF missing_tables IS NOT NULL THEN
    RAISE EXCEPTION 'Missing expected tables: %', missing_tables;
  END IF;
END;
$$;

SELECT current_database() AS database_name;

SELECT tablename
FROM pg_tables
WHERE schemaname = 'public'
ORDER BY tablename;
