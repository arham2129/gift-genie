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
