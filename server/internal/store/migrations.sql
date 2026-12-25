CREATE TABLE IF NOT EXISTS clients (
  id text PRIMARY KEY,
  token_hash bytea NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now(),
  last_seen timestamptz,
  status text NOT NULL DEFAULT 'active'
);

CREATE TABLE IF NOT EXISTS markets (
  id text PRIMARY KEY,
  version bigint NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS scans (
  id bigserial PRIMARY KEY,
  client_id text NOT NULL REFERENCES clients(id),
  market text NOT NULL REFERENCES markets(id),
  scanned_at timestamptz NOT NULL,
  received_at timestamptz NOT NULL DEFAULT now(),
  item_count integer NOT NULL,
  checksum bytea NOT NULL,
  client_version text
);

CREATE UNIQUE INDEX IF NOT EXISTS scans_client_checksum
  ON scans (client_id, checksum);

CREATE INDEX IF NOT EXISTS scans_market_scanned
  ON scans (market, scanned_at);

CREATE TABLE IF NOT EXISTS prices_latest (
  market text NOT NULL REFERENCES markets(id),
  item_key text NOT NULL,
  price bigint NOT NULL,
  quantity bigint NOT NULL,
  listings integer NOT NULL,
  scanned_at timestamptz NOT NULL,
  samples integer NOT NULL DEFAULT 1,
  PRIMARY KEY (market, item_key)
);

CREATE TABLE IF NOT EXISTS prices_hourly (
  market text NOT NULL,
  item_key text NOT NULL,
  bucket timestamptz NOT NULL,
  min_price bigint NOT NULL,
  max_price bigint NOT NULL,
  quantity bigint NOT NULL,
  samples integer NOT NULL DEFAULT 1,
  PRIMARY KEY (market, item_key, bucket)
);

CREATE INDEX IF NOT EXISTS prices_hourly_bucket
  ON prices_hourly (bucket);

CREATE TABLE IF NOT EXISTS items (
  item_id bigint PRIMARY KEY,
  name text NOT NULL,
  quality smallint NOT NULL DEFAULT 1,
  class_id smallint NOT NULL DEFAULT 0,
  subclass_id smallint NOT NULL DEFAULT 0,
  icon bigint NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE items ADD COLUMN IF NOT EXISTS item_level integer;
ALTER TABLE items ADD COLUMN IF NOT EXISTS required_level integer;
ALTER TABLE items ADD COLUMN IF NOT EXISTS bind_type integer;
ALTER TABLE items ADD COLUMN IF NOT EXISTS inventory_type integer;
ALTER TABLE items ADD COLUMN IF NOT EXISTS equip_loc text;
ALTER TABLE items ADD COLUMN IF NOT EXISTS armor integer;
ALTER TABLE items ADD COLUMN IF NOT EXISTS damage_min integer;
ALTER TABLE items ADD COLUMN IF NOT EXISTS damage_max integer;
ALTER TABLE items ADD COLUMN IF NOT EXISTS delay integer;
ALTER TABLE items ADD COLUMN IF NOT EXISTS vendor_price bigint;
ALTER TABLE items ADD COLUMN IF NOT EXISTS max_stack integer;
ALTER TABLE items ADD COLUMN IF NOT EXISTS unique_item boolean;
ALTER TABLE items ADD COLUMN IF NOT EXISTS set_id integer;
ALTER TABLE items ADD COLUMN IF NOT EXISTS stats jsonb;
ALTER TABLE items ADD COLUMN IF NOT EXISTS details jsonb;
ALTER TABLE items ADD COLUMN IF NOT EXISTS traits jsonb;
ALTER TABLE items ADD COLUMN IF NOT EXISTS details_text text;
ALTER TABLE items ADD COLUMN IF NOT EXISTS details_version integer NOT NULL DEFAULT 0;
ALTER TABLE items ADD COLUMN IF NOT EXISTS details_updated timestamptz;
ALTER TABLE items ADD COLUMN IF NOT EXISTS names jsonb NOT NULL DEFAULT '{}'::jsonb;

-- Localized tooltip/details per client locale. English remains in items.details
-- (canonical fallback); non-English uploads store their tooltip here.
CREATE TABLE IF NOT EXISTS item_localizations (
  item_id bigint NOT NULL REFERENCES items(item_id) ON DELETE CASCADE,
  locale text NOT NULL,
  details jsonb,
  traits jsonb,
  details_text text,
  details_version integer NOT NULL DEFAULT 0,
  details_updated timestamptz,
  PRIMARY KEY (item_id, locale)
);

CREATE INDEX IF NOT EXISTS item_localizations_details_text
  ON item_localizations (lower(details_text));

CREATE TABLE IF NOT EXISTS source_names (
  kind text NOT NULL,
  source_id bigint NOT NULL,
  locale text NOT NULL,
  name text NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (kind, source_id, locale)
);

-- Before names existed, items.name was overwritten by every metadata upload,
-- so Chinese client uploads replaced English names globally. Keep those names
-- as the zhCN localization and clear the English slot so EU/US regions show
-- English again (re-uploaded by updated English-market clients). Idempotent:
-- rows that already carry a names map are untouched.
UPDATE items
SET names = COALESCE(names, '{}'::jsonb) || jsonb_build_object('zhCN', name),
    name = ''
WHERE COALESCE(names, '{}'::jsonb) = '{}'::jsonb
  AND name ~ '[一-鿿]';

-- Carry legacy non-English (CJK) tooltips into zhCN localization and clear the
-- English canonical slot so English clients/admins can backfill it.
INSERT INTO item_localizations (item_id, locale, details, traits, details_text, details_version, details_updated)
SELECT item_id, 'zhCN', details, traits, details_text, details_version, details_updated
FROM items
WHERE details IS NOT NULL
  AND (details::text ~ '[一-鿿]' OR COALESCE(details_text, '') ~ '[一-鿿]')
ON CONFLICT (item_id, locale) DO NOTHING;

UPDATE items
SET details = NULL, traits = NULL, details_text = NULL,
    details_version = 0, details_updated = NULL
WHERE details IS NOT NULL
  AND (details::text ~ '[一-鿿]' OR COALESCE(details_text, '') ~ '[一-鿿]');

-- 0.5.2 allowed a non-English upload to seed items.name when no English name
-- existed yet. Clear that canonical column when it merely duplicates a
-- non-English localization; English market clients will repopulate it.
UPDATE items
SET name = ''
WHERE name <> ''
  AND COALESCE(names, '{}'::jsonb) <> '{}'::jsonb
  AND NOT (names ?| ARRAY['enUS','enGB','en'])
  AND EXISTS (
    SELECT 1 FROM jsonb_each_text(names) AS kv(key, value)
    WHERE kv.value = items.name
  );

CREATE INDEX IF NOT EXISTS items_traits_gin
  ON items USING gin (traits);

CREATE INDEX IF NOT EXISTS items_name_lower
  ON items (lower(name));

CREATE INDEX IF NOT EXISTS prices_latest_item_id
  ON prices_latest ((split_part(item_key, ':', 2)::bigint));

-- Per-key staleness reporting scans one market ordered by scan time.
CREATE INDEX IF NOT EXISTS prices_latest_market_scanned
  ON prices_latest (market, scanned_at);

-- Cross-market alert evaluation and item market lookups.
CREATE INDEX IF NOT EXISTS prices_latest_key_scanned
  ON prices_latest (item_key, scanned_at);

CREATE TABLE IF NOT EXISTS alerts (
  id bigserial PRIMARY KEY,
  client_id text NOT NULL REFERENCES clients(id),
  character text NOT NULL,
  item_key text NOT NULL,
  direction text NOT NULL,
  threshold bigint NOT NULL,
  armed boolean NOT NULL DEFAULT true,
  triggered_at timestamptz,
  price bigint,
  acked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (client_id, character, item_key)
);

CREATE INDEX IF NOT EXISTS alerts_client
  ON alerts (client_id);

CREATE INDEX IF NOT EXISTS alerts_item_key
  ON alerts (item_key);

CREATE TABLE IF NOT EXISTS login_codes (
  code_hash bytea PRIMARY KEY,
  client_id text NOT NULL REFERENCES clients(id),
  character text NOT NULL,
  expires_at timestamptz NOT NULL,
  used_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS login_codes_expires
  ON login_codes (expires_at);

CREATE TABLE IF NOT EXISTS web_sessions (
  token_hash bytea PRIMARY KEY,
  client_id text NOT NULL REFERENCES clients(id),
  character text NOT NULL,
  expires_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS web_sessions_expires
  ON web_sessions (expires_at);

CREATE TABLE IF NOT EXISTS watch_lists (
  client_id text NOT NULL REFERENCES clients(id),
  character text NOT NULL,
  items text[] NOT NULL DEFAULT '{}',
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (client_id, character)
);

CREATE TABLE IF NOT EXISTS prices_15m (
  market text NOT NULL,
  item_key text NOT NULL,
  bucket timestamptz NOT NULL,
  min_price bigint NOT NULL,
  max_price bigint NOT NULL,
  quantity bigint NOT NULL,
  samples integer NOT NULL DEFAULT 1,
  PRIMARY KEY (market, item_key, bucket)
);

CREATE INDEX IF NOT EXISTS prices_15m_bucket
  ON prices_15m (bucket);

CREATE TABLE IF NOT EXISTS prices_1m (
  market text NOT NULL,
  item_key text NOT NULL,
  bucket timestamptz NOT NULL,
  min_price bigint NOT NULL,
  max_price bigint NOT NULL,
  quantity bigint NOT NULL,
  samples integer NOT NULL DEFAULT 1,
  PRIMARY KEY (market, item_key, bucket)
);

CREATE INDEX IF NOT EXISTS prices_1m_bucket
  ON prices_1m (bucket);

-- prices_raw was superseded by the 1-minute aggregate table.
DROP TABLE IF EXISTS prices_raw;

CREATE TABLE IF NOT EXISTS ingest_jobs (
  id bigserial PRIMARY KEY,
  client_id text NOT NULL REFERENCES clients(id),
  market text NOT NULL,
  scanned_at timestamptz NOT NULL,
  checksum bytea NOT NULL,
  payload bytea NOT NULL,
  status text NOT NULL DEFAULT 'queued',
  attempts integer NOT NULL DEFAULT 0,
  error text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (client_id, checksum)
);

CREATE INDEX IF NOT EXISTS ingest_jobs_status_id
  ON ingest_jobs (status, id);

-- Older addon builds stored the client's "Retrieving item information"
-- placeholder as real tooltip data. Drop it so the backfill can retry and
-- the website does not serve placeholder text.
UPDATE items
SET details = NULL
WHERE details IS NOT NULL
  AND (
    details->'lines'->0->>'type' = '41'
    OR details->'lines'->0->>'left' = 'Retrieving item information'
  );

-- Tooltip fallback text for case-insensitive substring search. Only fills rows
-- that have not been backfilled yet, so the statement is idempotent.
UPDATE items
SET details_text = (
  SELECT string_agg(concat_ws(' ', line->>'left', line->>'right'), ' ')
  FROM jsonb_array_elements(details->'lines') AS line
)
WHERE details_text IS NULL
  AND details IS NOT NULL
  AND jsonb_typeof(details->'lines') = 'array';

CREATE TABLE IF NOT EXISTS item_sources (
  item_id bigint NOT NULL REFERENCES items(item_id) ON DELETE CASCADE,
  kind text NOT NULL,
  name text NOT NULL DEFAULT '',
  zone text NOT NULL DEFAULT '',
  note text NOT NULL DEFAULT '',
  price bigint NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (item_id, kind, name, zone, note)
);
ALTER TABLE item_sources ADD COLUMN IF NOT EXISTS price bigint NOT NULL DEFAULT 0;
CREATE INDEX IF NOT EXISTS item_sources_item_id ON item_sources (item_id);
ALTER TABLE item_sources ADD COLUMN IF NOT EXISTS source_id bigint;
ALTER TABLE item_sources ADD COLUMN IF NOT EXISTS reagents jsonb;
CREATE INDEX IF NOT EXISTS item_sources_source_id
  ON item_sources (kind, source_id);


-- Persistent per-client character names for the admin user overview.
CREATE TABLE IF NOT EXISTS client_characters (
  client_id text NOT NULL REFERENCES clients(id),
  character text NOT NULL,
  first_seen timestamptz NOT NULL DEFAULT now(),
  last_seen timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (client_id, character)
);
