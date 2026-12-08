CREATE TABLE IF NOT EXISTS users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name varchar(120) NOT NULL,
  email varchar(254) NOT NULL,
  password_hash text NOT NULL,
  role varchar(20) NOT NULL DEFAULT 'driver' CHECK (role IN ('driver', 'provider', 'admin')),
  university varchar(160),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS users_email_lower_unique ON users (lower(email));

CREATE TABLE IF NOT EXISTS parking_spots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name varchar(160) NOT NULL,
  landmark varchar(200) NOT NULL,
  address varchar(240) NOT NULL,
  latitude double precision NOT NULL CHECK (latitude BETWEEN -90 AND 90),
  longitude double precision NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  hourly_rate integer NOT NULL CHECK (hourly_rate > 0),
  total_spaces integer NOT NULL CHECK (total_spaces > 0),
  available_spaces integer NOT NULL CHECK (available_spaces BETWEEN 0 AND total_spaces),
  walk_minutes integer NOT NULL DEFAULT 0 CHECK (walk_minutes >= 0),
  distance_km double precision NOT NULL DEFAULT 0 CHECK (distance_km >= 0),
  vehicle_types varchar(120) NOT NULL DEFAULT 'Car',
  rating double precision NOT NULL CHECK (rating BETWEEN 0 AND 5),
  is_covered boolean NOT NULL DEFAULT false,
  owner_id uuid REFERENCES users(id) ON DELETE SET NULL,
  university varchar(160),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (available_spaces <= total_spaces)
);

CREATE TABLE IF NOT EXISTS reservations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  spot_id uuid NOT NULL REFERENCES parking_spots(id) ON DELETE RESTRICT,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL,
  hours integer NOT NULL CHECK (hours BETWEEN 1 AND 24),
  total_price integer NOT NULL CHECK (total_price > 0),
  status varchar(30) NOT NULL DEFAULT 'pending_payment'
    CHECK (status IN ('pending_approval', 'pending_payment', 'confirmed', 'rejected', 'cancelled', 'expired', 'completed')),
  payment_status varchar(30) NOT NULL DEFAULT 'unpaid'
    CHECK (payment_status IN ('unpaid', 'paid', 'refund_pending', 'refunded')),
  rejection_reason text,
  reviewed_at timestamptz,
  expires_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (ends_at > starts_at)
);

CREATE INDEX IF NOT EXISTS reservations_user_created_idx ON reservations (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS reservations_expiry_idx ON reservations (status, expires_at);
CREATE INDEX IF NOT EXISTS reservations_spot_time_idx ON reservations (spot_id, starts_at, ends_at);

CREATE TABLE IF NOT EXISTS payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reservation_id uuid NOT NULL UNIQUE REFERENCES reservations(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  provider varchar(30) NOT NULL,
  tracker varchar(160),
  amount bigint NOT NULL CHECK (amount > 0),
  currency char(3) NOT NULL,
  status varchar(30) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'succeeded', 'failed', 'refund_pending', 'refunded')),
  checkout_url text,
  raw_payload jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS payments_tracker_unique ON payments (tracker) WHERE tracker IS NOT NULL;
CREATE INDEX IF NOT EXISTS payments_user_idx ON payments (user_id, created_at DESC);

CREATE TABLE IF NOT EXISTS webhook_events (
  event_id varchar(200) PRIMARY KEY,
  provider varchar(30) NOT NULL,
  payload jsonb NOT NULL,
  processed boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS webhook_events_unprocessed_idx ON webhook_events (processed, created_at);

-- Evolve databases created before vehicle types replaced walk/distance.
ALTER TABLE parking_spots ADD COLUMN IF NOT EXISTS vehicle_types varchar(120) NOT NULL DEFAULT 'Car';
ALTER TABLE parking_spots ALTER COLUMN walk_minutes SET DEFAULT 0;
ALTER TABLE parking_spots ALTER COLUMN distance_km SET DEFAULT 0;

-- University providers: each provider account belongs to one university.
ALTER TABLE users ADD COLUMN IF NOT EXISTS university varchar(160);
ALTER TABLE users DROP CONSTRAINT IF EXISTS users_role_check;
ALTER TABLE users ADD CONSTRAINT users_role_check
  CHECK (role IN ('driver', 'provider', 'admin'));

ALTER TABLE parking_spots ADD COLUMN IF NOT EXISTS university varchar(160);

-- Unread badges: when each account last viewed its "new" lists.
ALTER TABLE users ADD COLUMN IF NOT EXISTS reservations_seen_at timestamptz NOT NULL DEFAULT now();
ALTER TABLE users ADD COLUMN IF NOT EXISTS requests_seen_at timestamptz NOT NULL DEFAULT now();
ALTER TABLE users ADD COLUMN IF NOT EXISTS users_seen_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE reservations ADD COLUMN IF NOT EXISTS rejection_reason text;
ALTER TABLE reservations ADD COLUMN IF NOT EXISTS reviewed_at timestamptz;
ALTER TABLE reservations DROP CONSTRAINT IF EXISTS reservations_status_check;
ALTER TABLE reservations ADD CONSTRAINT reservations_status_check
  CHECK (status IN ('pending_approval', 'pending_payment', 'confirmed', 'rejected', 'cancelled', 'expired', 'completed'));

INSERT INTO parking_spots (
  name, landmark, address, latitude, longitude, hourly_rate,
  total_spaces, available_spaces, rating, is_covered, vehicle_types
)
SELECT * FROM (VALUES
  ('University Gate Parking', 'Near University Main Gate', 'H-11, Islamabad', 33.6938::double precision, 73.0572::double precision, 50, 40, 12, 4.7::double precision, false, 'Car, Bike'),
  ('Library Street Garage', 'Opposite Central Library', 'G-9, Islamabad', 33.6902::double precision, 73.0721::double precision, 75, 25, 8, 4.8::double precision, true, 'Car'),
  ('Civic Center Parking', 'Beside Civic Center', 'G-10, Islamabad', 33.6965::double precision, 73.0224::double precision, 45, 35, 16, 4.4::double precision, false, 'Car, Bike'),
  ('Market Square Garage', 'Above Market Square', 'F-11, Islamabad', 33.7031::double precision, 72.9864::double precision, 90, 30, 6, 4.6::double precision, true, 'Car'),
  ('Riphah Parking Lot', 'Riphah International University', 'I-14, Islamabad', 33.6691::double precision, 73.1118::double precision, 140, 50, 10, 4.5::double precision, false, 'Car, Bike'),
  ('Playground Parking', 'Near Children’s Playground', 'F-10, Islamabad', 33.6977::double precision, 73.0162::double precision, 100, 100, 30, 4.3::double precision, false, 'Car, Van')
) AS seed(name, landmark, address, latitude, longitude, hourly_rate, total_spaces, available_spaces, rating, is_covered, vehicle_types)
WHERE NOT EXISTS (SELECT 1 FROM parking_spots);

-- University parking lots routed to their respective providers.
UPDATE parking_spots
SET university = 'Riphah International University'
WHERE name = 'Riphah Parking Lot' AND university IS NULL;

INSERT INTO parking_spots (
  name, landmark, address, latitude, longitude, hourly_rate,
  total_spaces, available_spaces, rating, is_covered, vehicle_types, university
)
SELECT * FROM (VALUES
  ('AIOU Campus Parking', 'Allama Iqbal University', 'Sector H-8, Islamabad', 33.6859::double precision, 73.0582::double precision, 100, 45, 18, 4.4::double precision, false, 'Car, Bike', 'Allama Iqbal University'),
  ('NUST Campus Parking', 'NUST Main Campus', 'Sector H-12, Islamabad', 33.6415::double precision, 72.9925::double precision, 120, 60, 25, 4.8::double precision, true, 'Car, Bike, Van', 'NUST'),
  ('CUST Campus Parking', 'Capital University of Science & Technology', 'Islamabad Expressway, Islamabad', 33.5589::double precision, 73.1605::double precision, 110, 40, 15, 4.3::double precision, false, 'Car, Bike', 'CUST'),
  ('NUTECH Campus Parking', 'National University of Technology', 'IJP Road, Sector I-12, Islamabad', 33.6590::double precision, 72.9760::double precision, 90, 35, 12, 4.2::double precision, false, 'Car, Bike', 'NUTECH')
) AS seed(name, landmark, address, latitude, longitude, hourly_rate, total_spaces, available_spaces, rating, is_covered, vehicle_types, university)
WHERE NOT EXISTS (SELECT 1 FROM parking_spots p WHERE p.name = seed.name);

-- The API connects directly as the database owner. Supabase's public Data API
-- must not expose these tables without policies, so deny it by default.
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE parking_spots ENABLE ROW LEVEL SECURITY;
ALTER TABLE reservations ENABLE ROW LEVEL SECURITY;
ALTER TABLE payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE webhook_events ENABLE ROW LEVEL SECURITY;

-- Push notifications: one row per (device token, account) pair, because a
-- single device can stay registered for multiple accounts.
CREATE TABLE IF NOT EXISTS device_tokens (
  token text NOT NULL,
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  platform varchar(20) NOT NULL DEFAULT 'android',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (token, user_id)
);
ALTER TABLE device_tokens ENABLE ROW LEVEL SECURITY;

-- Driver reminders before a payment hold expires.
ALTER TABLE reservations ADD COLUMN IF NOT EXISTS reminder_sent_at timestamptz;


-- Password reset one-time codes (hashed, 10-minute lifetime, 5 attempts).
CREATE TABLE IF NOT EXISTS password_resets (
  email text PRIMARY KEY,
  otp_hash text NOT NULL,
  expires_at timestamptz NOT NULL,
  attempts integer NOT NULL DEFAULT 0,
  sent_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE password_resets ENABLE ROW LEVEL SECURITY;
