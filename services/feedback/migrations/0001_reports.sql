-- One row per report ID, so a retry can't file twice and the daily limit can be counted.
-- Nothing the person wrote is stored here.
CREATE TABLE reports (
  id TEXT PRIMARY KEY,
  claimed_at INTEGER NOT NULL,
  filed_at INTEGER
) WITHOUT ROWID;

CREATE INDEX reports_claimed_at ON reports (claimed_at);
