-- Green Bell NPC Financial Control
-- Currency amounts are stored as integer cents (R cents), never floating point.
-- Posted journal entries are immutable. Corrections must use reversal entries.
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS workspace_users (
  id TEXT PRIMARY KEY,
  email TEXT NOT NULL COLLATE NOCASE UNIQUE,
  display_name TEXT NOT NULL,
  password_hash TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('admin','finance_manager','approver','member','auditor')),
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','suspended','invited')),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  last_login_at TEXT
);

CREATE TABLE IF NOT EXISTS workspace_sessions (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES workspace_users(id),
  token_hash TEXT NOT NULL UNIQUE,
  expires_at TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  revoked_at TEXT,
  user_agent TEXT
);
CREATE INDEX IF NOT EXISTS idx_sessions_user ON workspace_sessions(user_id);
CREATE INDEX IF NOT EXISTS idx_sessions_expiry ON workspace_sessions(expires_at);

CREATE TABLE IF NOT EXISTS financial_periods (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  starts_on TEXT NOT NULL,
  ends_on TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','locked')),
  created_by TEXT NOT NULL REFERENCES workspace_users(id),
  locked_by TEXT REFERENCES workspace_users(id),
  locked_at TEXT,
  CHECK (starts_on <= ends_on),
  UNIQUE(starts_on, ends_on)
);

CREATE TABLE IF NOT EXISTS funds (
  id TEXT PRIMARY KEY,
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  funder_name TEXT,
  restriction_notes TEXT,
  opening_balance_cents INTEGER NOT NULL DEFAULT 0 CHECK (opening_balance_cents >= 0),
  active INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0,1)),
  created_by TEXT NOT NULL REFERENCES workspace_users(id),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);

CREATE TABLE IF NOT EXISTS financial_accounts (
  id TEXT PRIMARY KEY,
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  account_type TEXT NOT NULL CHECK (account_type IN ('asset','liability','equity','income','expense')),
  parent_id TEXT REFERENCES financial_accounts(id),
  is_control_account INTEGER NOT NULL DEFAULT 0 CHECK (is_control_account IN (0,1)),
  active INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0,1)),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);

CREATE TABLE IF NOT EXISTS financial_parties (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  party_type TEXT NOT NULL CHECK (party_type IN ('funder','customer','supplier','creditor','employee','other')),
  registration_reference TEXT,
  email TEXT,
  phone TEXT,
  notes TEXT,
  created_by TEXT NOT NULL REFERENCES workspace_users(id),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
CREATE INDEX IF NOT EXISTS idx_financial_parties_name ON financial_parties(name);

CREATE TABLE IF NOT EXISTS budgets (
  id TEXT PRIMARY KEY,
  period_id TEXT NOT NULL REFERENCES financial_periods(id),
  fund_id TEXT REFERENCES funds(id),
  account_id TEXT NOT NULL REFERENCES financial_accounts(id),
  approved_amount_cents INTEGER NOT NULL CHECK (approved_amount_cents >= 0),
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','submitted','approved','rejected','closed')),
  justification TEXT NOT NULL,
  approval_reference TEXT,
  created_by TEXT NOT NULL REFERENCES workspace_users(id),
  submitted_at TEXT,
  approved_by TEXT REFERENCES workspace_users(id),
  approved_at TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  UNIQUE(period_id, fund_id, account_id)
);
CREATE INDEX IF NOT EXISTS idx_budgets_period ON budgets(period_id,status);

CREATE TABLE IF NOT EXISTS journal_entries (
  id TEXT PRIMARY KEY,
  entry_number TEXT NOT NULL UNIQUE,
  transaction_date TEXT NOT NULL,
  description TEXT NOT NULL,
  source_type TEXT NOT NULL CHECK (source_type IN ('manual','receivable','payable','receipt','payment','opening_balance','adjustment','reversal','bank_fee','other')),
  source_id TEXT,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','pending_approval','posted','rejected')),
  reversal_of_id TEXT REFERENCES journal_entries(id),
  created_by TEXT NOT NULL REFERENCES workspace_users(id),
  submitted_at TEXT,
  approved_by TEXT REFERENCES workspace_users(id),
  approved_at TEXT,
  posted_by TEXT REFERENCES workspace_users(id),
  posted_at TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  notes TEXT
);
CREATE INDEX IF NOT EXISTS idx_journal_date ON journal_entries(transaction_date,status);
CREATE INDEX IF NOT EXISTS idx_journal_source ON journal_entries(source_type,source_id);

CREATE TABLE IF NOT EXISTS journal_lines (
  id TEXT PRIMARY KEY,
  journal_entry_id TEXT NOT NULL REFERENCES journal_entries(id),
  line_number INTEGER NOT NULL,
  account_id TEXT NOT NULL REFERENCES financial_accounts(id),
  fund_id TEXT REFERENCES funds(id),
  party_id TEXT REFERENCES financial_parties(id),
  description TEXT,
  debit_cents INTEGER NOT NULL DEFAULT 0 CHECK (debit_cents >= 0),
  credit_cents INTEGER NOT NULL DEFAULT 0 CHECK (credit_cents >= 0),
  CHECK ((debit_cents > 0 AND credit_cents = 0) OR (credit_cents > 0 AND debit_cents = 0)),
  UNIQUE(journal_entry_id,line_number)
);
CREATE INDEX IF NOT EXISTS idx_journal_lines_account ON journal_lines(account_id);
CREATE INDEX IF NOT EXISTS idx_journal_lines_fund ON journal_lines(fund_id);

CREATE TABLE IF NOT EXISTS receivables (
  id TEXT PRIMARY KEY,
  party_id TEXT NOT NULL REFERENCES financial_parties(id),
  reference TEXT NOT NULL UNIQUE,
  description TEXT NOT NULL,
  issue_date TEXT NOT NULL,
  due_date TEXT NOT NULL,
  total_cents INTEGER NOT NULL CHECK (total_cents > 0),
  fund_id TEXT REFERENCES funds(id),
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('draft','open','part_paid','paid','overdue','written_off','cancelled')),
  recognition_entry_id TEXT REFERENCES journal_entries(id),
  created_by TEXT NOT NULL REFERENCES workspace_users(id),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  CHECK (issue_date <= due_date)
);
CREATE INDEX IF NOT EXISTS idx_receivables_due ON receivables(status,due_date);

CREATE TABLE IF NOT EXISTS payables (
  id TEXT PRIMARY KEY,
  party_id TEXT NOT NULL REFERENCES financial_parties(id),
  reference TEXT NOT NULL UNIQUE,
  description TEXT NOT NULL,
  invoice_date TEXT NOT NULL,
  due_date TEXT NOT NULL,
  total_cents INTEGER NOT NULL CHECK (total_cents > 0),
  fund_id TEXT REFERENCES funds(id),
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('draft','open','part_paid','paid','overdue','disputed','cancelled')),
  recognition_entry_id TEXT REFERENCES journal_entries(id),
  created_by TEXT NOT NULL REFERENCES workspace_users(id),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  CHECK (invoice_date <= due_date)
);
CREATE INDEX IF NOT EXISTS idx_payables_due ON payables(status,due_date);

CREATE TABLE IF NOT EXISTS settlements (
  id TEXT PRIMARY KEY,
  settlement_type TEXT NOT NULL CHECK (settlement_type IN ('receipt','payment')),
  party_id TEXT REFERENCES financial_parties(id),
  settlement_date TEXT NOT NULL,
  amount_cents INTEGER NOT NULL CHECK (amount_cents > 0),
  payment_method TEXT NOT NULL CHECK (payment_method IN ('eft','cash','card','debit_order','other')),
  bank_reference TEXT,
  bank_account_id TEXT REFERENCES bank_accounts(id),
  journal_entry_id TEXT NOT NULL REFERENCES journal_entries(id),
  evidence_document_id TEXT REFERENCES evidence_documents(id),
  recorded_by TEXT NOT NULL REFERENCES workspace_users(id),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);

CREATE TABLE IF NOT EXISTS settlement_allocations (
  id TEXT PRIMARY KEY,
  settlement_id TEXT NOT NULL REFERENCES settlements(id),
  receivable_id TEXT REFERENCES receivables(id),
  payable_id TEXT REFERENCES payables(id),
  amount_cents INTEGER NOT NULL CHECK (amount_cents > 0),
  CHECK ((receivable_id IS NOT NULL AND payable_id IS NULL) OR (receivable_id IS NULL AND payable_id IS NOT NULL))
);

CREATE TABLE IF NOT EXISTS bank_accounts (
  id TEXT PRIMARY KEY,
  label TEXT NOT NULL,
  bank_name TEXT NOT NULL,
  masked_account_number TEXT,
  ledger_account_id TEXT NOT NULL REFERENCES financial_accounts(id),
  active INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0,1)),
  created_by TEXT NOT NULL REFERENCES workspace_users(id)
);

CREATE TABLE IF NOT EXISTS evidence_documents (
  id TEXT PRIMARY KEY,
  storage_key TEXT NOT NULL UNIQUE,
  original_filename TEXT NOT NULL,
  mime_type TEXT NOT NULL,
  size_bytes INTEGER NOT NULL CHECK (size_bytes > 0),
  sha256 TEXT NOT NULL,
  related_type TEXT,
  related_id TEXT,
  uploaded_by TEXT NOT NULL REFERENCES workspace_users(id),
  uploaded_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);

CREATE TABLE IF NOT EXISTS budget_exceptions (
  id TEXT PRIMARY KEY,
  budget_id TEXT NOT NULL REFERENCES budgets(id),
  journal_entry_id TEXT NOT NULL REFERENCES journal_entries(id),
  excess_cents INTEGER NOT NULL CHECK (excess_cents > 0),
  reason TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  requested_by TEXT NOT NULL REFERENCES workspace_users(id),
  decided_by TEXT REFERENCES workspace_users(id),
  decided_at TEXT,
  decision_note TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);

CREATE TABLE IF NOT EXISTS audit_events (
  id TEXT PRIMARY KEY,
  actor_user_id TEXT REFERENCES workspace_users(id),
  action TEXT NOT NULL,
  entity_type TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  before_json TEXT,
  after_json TEXT,
  reason TEXT,
  ip_hash TEXT,
  request_id TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
CREATE INDEX IF NOT EXISTS idx_audit_entity ON audit_events(entity_type,entity_id,created_at);
CREATE INDEX IF NOT EXISTS idx_audit_actor ON audit_events(actor_user_id,created_at);

CREATE TABLE IF NOT EXISTS bank_reconciliations (
  id TEXT PRIMARY KEY,
  bank_account_id TEXT NOT NULL REFERENCES bank_accounts(id),
  statement_start TEXT NOT NULL,
  statement_end TEXT NOT NULL,
  statement_closing_cents INTEGER NOT NULL,
  ledger_closing_cents INTEGER NOT NULL,
  difference_cents INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','review','approved')),
  prepared_by TEXT NOT NULL REFERENCES workspace_users(id),
  approved_by TEXT REFERENCES workspace_users(id),
  approved_at TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  CHECK (statement_start <= statement_end)
);

-- Posted accounting records are immutable. Do not edit or delete them; reverse them.
CREATE TRIGGER IF NOT EXISTS prevent_posted_journal_update
BEFORE UPDATE ON journal_entries
WHEN OLD.status = 'posted'
BEGIN
  SELECT RAISE(ABORT, 'Posted journal entries are immutable. Create a reversal entry.');
END;

CREATE TRIGGER IF NOT EXISTS prevent_posted_journal_delete
BEFORE DELETE ON journal_entries
WHEN OLD.status = 'posted'
BEGIN
  SELECT RAISE(ABORT, 'Posted journal entries cannot be deleted.');
END;

CREATE TRIGGER IF NOT EXISTS prevent_posted_line_insert
BEFORE INSERT ON journal_lines
WHEN (SELECT status FROM journal_entries WHERE id = NEW.journal_entry_id) = 'posted'
BEGIN
  SELECT RAISE(ABORT, 'Cannot add lines to a posted journal entry.');
END;

CREATE TRIGGER IF NOT EXISTS prevent_posted_line_update
BEFORE UPDATE ON journal_lines
WHEN (SELECT status FROM journal_entries WHERE id = OLD.journal_entry_id) = 'posted'
BEGIN
  SELECT RAISE(ABORT, 'Cannot change lines in a posted journal entry.');
END;

CREATE TRIGGER IF NOT EXISTS prevent_posted_line_delete
BEFORE DELETE ON journal_lines
WHEN (SELECT status FROM journal_entries WHERE id = OLD.journal_entry_id) = 'posted'
BEGIN
  SELECT RAISE(ABORT, 'Cannot delete lines from a posted journal entry.');
END;

CREATE TRIGGER IF NOT EXISTS validate_journal_before_post
BEFORE UPDATE OF status ON journal_entries
WHEN NEW.status = 'posted' AND OLD.status <> 'posted'
BEGIN
  SELECT CASE
    WHEN (SELECT COUNT(*) FROM journal_lines WHERE journal_entry_id = NEW.id) < 2
    THEN RAISE(ABORT, 'A posted journal entry requires at least two lines.')
  END;
  SELECT CASE
    WHEN (SELECT COALESCE(SUM(debit_cents),0) FROM journal_lines WHERE journal_entry_id = NEW.id)
       <> (SELECT COALESCE(SUM(credit_cents),0) FROM journal_lines WHERE journal_entry_id = NEW.id)
    THEN RAISE(ABORT, 'Journal entry is not balanced.')
  END;
  SELECT CASE
    WHEN EXISTS (SELECT 1 FROM financial_periods p WHERE p.status = 'locked' AND NEW.transaction_date BETWEEN p.starts_on AND p.ends_on)
    THEN RAISE(ABORT, 'Cannot post into a locked financial period.')
  END;
END;

CREATE TRIGGER IF NOT EXISTS prevent_audit_update
BEFORE UPDATE ON audit_events
BEGIN
  SELECT RAISE(ABORT, 'Audit events are append-only.');
END;
CREATE TRIGGER IF NOT EXISTS prevent_audit_delete
BEFORE DELETE ON audit_events
BEGIN
  SELECT RAISE(ABORT, 'Audit events cannot be deleted.');
END;

CREATE TRIGGER IF NOT EXISTS prevent_posted_settlement_update
BEFORE UPDATE ON settlements
WHEN (SELECT status FROM journal_entries WHERE id = OLD.journal_entry_id) = 'posted'
BEGIN
  SELECT RAISE(ABORT, 'Posted settlements cannot be changed.');
END;
CREATE TRIGGER IF NOT EXISTS prevent_posted_settlement_delete
BEFORE DELETE ON settlements
WHEN (SELECT status FROM journal_entries WHERE id = OLD.journal_entry_id) = 'posted'
BEGIN
  SELECT RAISE(ABORT, 'Posted settlements cannot be deleted.');
END;
