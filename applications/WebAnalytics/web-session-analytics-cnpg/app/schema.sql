CREATE TABLE IF NOT EXISTS sessions (id text PRIMARY KEY, started timestamptz NOT NULL DEFAULT now(), seen timestamptz NOT NULL DEFAULT now(), requests bigint NOT NULL DEFAULT 1, country text NOT NULL, browser text NOT NULL, os text NOT NULL, device text NOT NULL, ip_version text NOT NULL, pod text NOT NULL, client jsonb NOT NULL DEFAULT '{}');
CREATE INDEX IF NOT EXISTS sessions_seen ON sessions(seen);
CREATE INDEX IF NOT EXISTS sessions_started ON sessions(started);
