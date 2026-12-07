CREATE TABLE IF NOT EXISTS users (
  id           TEXT PRIMARY KEY,
  email        TEXT NOT NULL UNIQUE,
  salt         TEXT NOT NULL,
  hash         TEXT NOT NULL,
  created      INTEGER NOT NULL,
  fails        INTEGER NOT NULL DEFAULT 0,
  locked_until INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS sessions (
  token_hash TEXT PRIMARY KEY,
  user_id    TEXT NOT NULL,
  created    INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS backups (
  user_id TEXT NOT NULL,
  version INTEGER NOT NULL,
  part    INTEGER NOT NULL,
  data    BLOB NOT NULL,
  created INTEGER NOT NULL,
  PRIMARY KEY (user_id, version, part)
);

-- Resumen del día para los widgets (se lee con un código, sin contraseña).
CREATE TABLE IF NOT EXISTS feeds (
  user_id   TEXT PRIMARY KEY,
  code_hash TEXT NOT NULL UNIQUE,
  data      TEXT NOT NULL DEFAULT '',
  updated   INTEGER NOT NULL
);
