-- Green Bell NPC: isolated finance-section access control.
-- Apply after 0001_financial_control.sql.
-- Finance access is explicitly granted; ordinary workspace roles never imply it.

CREATE TABLE IF NOT EXISTS finance_access_grants (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL UNIQUE REFERENCES workspace_users(id),
  access_level TEXT NOT NULL CHECK (access_level IN ('operator','viewer')),
  active INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0,1)),
  granted_by TEXT NOT NULL REFERENCES workspace_users(id),
  granted_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  revoked_by TEXT REFERENCES workspace_users(id),
  revoked_at TEXT,
  notes TEXT,
  CHECK (
    (active = 1 AND revoked_at IS NULL) OR
    (active = 0 AND revoked_at IS NOT NULL)
  )
);

-- There can only ever be one active finance operator account.
CREATE UNIQUE INDEX IF NOT EXISTS idx_one_active_finance_operator
ON finance_access_grants(access_level)
WHERE access_level = 'operator' AND active = 1;

CREATE INDEX IF NOT EXISTS idx_finance_grants_user_active
ON finance_access_grants(user_id, active, access_level);

-- Record generated full-system PDF reports without storing report contents publicly.
CREATE TABLE IF NOT EXISTS finance_report_exports (
  id TEXT PRIMARY KEY,
  report_type TEXT NOT NULL DEFAULT 'full_system'
    CHECK (report_type IN ('full_system','period','ledger','budget','receivables','payables','audit')),
  period_start TEXT,
  period_end TEXT,
  generated_by TEXT NOT NULL REFERENCES workspace_users(id),
  generated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  file_sha256 TEXT,
  storage_key TEXT,
  status TEXT NOT NULL DEFAULT 'generated'
    CHECK (status IN ('generated','failed','expired'))
);

CREATE INDEX IF NOT EXISTS idx_finance_exports_date
ON finance_report_exports(generated_at);

-- The finance API must authorize every request against finance_access_grants.
-- Do not infer finance access from workspace_users.role, including admin.
-- Viewer grants are strictly read-only. Only the single operator can create/update
-- draft records; posting/approval controls remain server-enforced.
