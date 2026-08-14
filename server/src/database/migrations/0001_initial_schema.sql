BEGIN;

CREATE EXTENSION IF NOT EXISTS citext;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TYPE event_kind AS ENUM ('PERSONAL', 'GROUP');
CREATE TYPE event_status AS ENUM ('SCHEDULED', 'CANCELLED');
CREATE TYPE recurrence_frequency AS ENUM ('DAILY', 'WEEKLY', 'MONTHLY');
CREATE TYPE connection_status AS ENUM ('PENDING', 'ACCEPTED', 'DECLINED', 'BLOCKED');
CREATE TYPE calendar_permission AS ENUM ('BUSY_ONLY', 'VIEW_DETAILS');
CREATE TYPE participant_role AS ENUM ('ORGANIZER', 'INVITEE');
CREATE TYPE participant_response AS ENUM ('PENDING', 'ACCEPTED', 'DECLINED', 'EXPIRED');
CREATE TYPE notification_type AS ENUM (
  'CONNECTION_REQUEST',
  'CONNECTION_ACCEPTED',
  'EVENT_INVITATION',
  'EVENT_RESPONSE',
  'EVENT_UPDATED',
  'EVENT_CANCELLED'
);

CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email CITEXT NOT NULL UNIQUE,
  username CITEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  display_name VARCHAR(100) NOT NULL,
  avatar_url TEXT,
  timezone VARCHAR(64) NOT NULL DEFAULT 'Asia/Ho_Chi_Minh',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE calendars (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  name VARCHAR(100) NOT NULL,
  color VARCHAR(20),
  is_default BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  calendar_id UUID NOT NULL REFERENCES calendars(id) ON DELETE CASCADE,
  creator_id UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  kind event_kind NOT NULL,
  status event_status NOT NULL DEFAULT 'SCHEDULED',
  title VARCHAR(255) NOT NULL,
  description TEXT,
  location VARCHAR(255),
  start_at TIMESTAMPTZ NOT NULL,
  end_at TIMESTAMPTZ NOT NULL,
  timezone VARCHAR(64) NOT NULL,
  is_all_day BOOLEAN NOT NULL DEFAULT false,
  is_private BOOLEAN NOT NULL DEFAULT false,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT events_valid_time_range CHECK (end_at > start_at)
);

CREATE TABLE event_recurrences (
  event_id UUID PRIMARY KEY REFERENCES events(id) ON DELETE CASCADE,
  frequency recurrence_frequency NOT NULL,
  interval SMALLINT NOT NULL DEFAULT 1 CHECK (interval > 0),
  by_weekdays SMALLINT[],
  until_at TIMESTAMPTZ,
  occurrence_count INTEGER CHECK (occurrence_count IS NULL OR occurrence_count > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT recurrence_one_end_condition CHECK (
    NOT (until_at IS NOT NULL AND occurrence_count IS NOT NULL)
  )
);

CREATE TABLE connections (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  addressee_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  status connection_status NOT NULL DEFAULT 'PENDING',
  responded_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT connections_no_self_connection CHECK (requester_id <> addressee_id)
);

CREATE TABLE calendar_access (
  calendar_id UUID NOT NULL REFERENCES calendars(id) ON DELETE CASCADE,
  viewer_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  permission calendar_permission NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (calendar_id, viewer_id)
);

CREATE TABLE event_participants (
  event_id UUID NOT NULL REFERENCES events(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role participant_role NOT NULL,
  response participant_response NOT NULL DEFAULT 'PENDING',
  responded_at TIMESTAMPTZ,
  response_deadline_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (event_id, user_id)
);

CREATE TABLE notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  type notification_type NOT NULL,
  title VARCHAR(255) NOT NULL,
  body TEXT,
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  read_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER users_set_updated_at
  BEFORE UPDATE ON users
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER calendars_set_updated_at
  BEFORE UPDATE ON calendars
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER events_set_updated_at
  BEFORE UPDATE ON events
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER event_recurrences_set_updated_at
  BEFORE UPDATE ON event_recurrences
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER connections_set_updated_at
  BEFORE UPDATE ON connections
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER calendar_access_set_updated_at
  BEFORE UPDATE ON calendar_access
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER event_participants_set_updated_at
  BEFORE UPDATE ON event_participants
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE UNIQUE INDEX calendars_one_default_per_owner
  ON calendars(owner_id)
  WHERE is_default;

CREATE UNIQUE INDEX connections_unique_pair
  ON connections (
    LEAST(requester_id, addressee_id),
    GREATEST(requester_id, addressee_id)
  );

CREATE INDEX calendars_by_owner
  ON calendars(owner_id);

CREATE INDEX events_by_calendar_and_start
  ON events(calendar_id, start_at)
  WHERE status = 'SCHEDULED';

CREATE INDEX events_by_creator_and_start
  ON events(creator_id, start_at)
  WHERE status = 'SCHEDULED';

CREATE INDEX connections_by_addressee_and_status
  ON connections(addressee_id, status, created_at DESC);

CREATE INDEX calendar_access_by_viewer
  ON calendar_access(viewer_id);

CREATE INDEX event_participants_by_user_and_response
  ON event_participants(user_id, response);

CREATE UNIQUE INDEX event_participants_one_organizer
  ON event_participants(event_id)
  WHERE role = 'ORGANIZER';

CREATE INDEX notifications_by_recipient_and_created
  ON notifications(recipient_id, created_at DESC);

CREATE INDEX notifications_unread_by_recipient
  ON notifications(recipient_id, created_at DESC)
  WHERE read_at IS NULL;

COMMIT;
