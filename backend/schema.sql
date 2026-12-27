CREATE EXTENSION IF NOT EXISTS vector;
CREATE TABLE IF NOT EXISTS jobs (
 id text PRIMARY KEY, title text NOT NULL, body text NOT NULL,
 state text NOT NULL DEFAULT 'queued' CHECK (state IN ('queued','ready','failed')),
 created timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS passages (
 doc text REFERENCES jobs(id) ON DELETE CASCADE, pos integer,
 body text NOT NULL, embedding vector(512) NOT NULL,
 PRIMARY KEY (doc,pos)
);
ALTER TABLE passages ADD COLUMN IF NOT EXISTS semantic vector(384);
CREATE INDEX IF NOT EXISTS passages_words ON passages USING gin(to_tsvector('english',body));
CREATE INDEX IF NOT EXISTS passages_semantic ON passages USING hnsw(semantic vector_cosine_ops);
CREATE TABLE IF NOT EXISTS students(
 handle text PRIMARY KEY, password_hash text NOT NULL, revision bigint NOT NULL DEFAULT 0,
 snapshot jsonb NOT NULL DEFAULT '{}', last_write text);
CREATE TABLE IF NOT EXISTS sessions(
 digest text PRIMARY KEY, owner text REFERENCES students ON DELETE CASCADE, expires timestamptz NOT NULL);
CREATE TABLE IF NOT EXISTS reminders(
 owner text REFERENCES students ON DELETE CASCADE, key text NOT NULL, title text NOT NULL,
 due timestamptz NOT NULL, delivered timestamptz, PRIMARY KEY(owner,key));
CREATE INDEX IF NOT EXISTS pending_reminders ON reminders(due) WHERE delivered IS NULL;
CREATE TABLE IF NOT EXISTS places(
 name text PRIMARY KEY, location text NOT NULL, detail text NOT NULL);
INSERT INTO places VALUES
('Room 204','Teaching block · Level 2','Data Structures'),
('Lab 04','Computing block · Level 1','Software Engineering'),
('Room 112','Teaching block · Level 1','Database Systems'),
('Library','Main block · Ground floor','Books and study areas'),
('Academic office','Main block · Level 1','Registration and course advice')
ON CONFLICT DO NOTHING;
