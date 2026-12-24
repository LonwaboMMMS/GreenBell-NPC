# Green Bell NPC — Financial Control Backend

## Purpose
A controlled financial register for expenditure, receipts, budgets, accounts receivable, creditors/accounts payable, evidence, bank reconciliation and a traceable audit history.

## Current status
The workspace financial screen is a browser-only prototype. This backend schema is the next implementation layer. It is **not live** until a Cloudflare D1 database is created, the migration is applied, the Pages project is bound to D1, and authenticated API routes are deployed. Do not enter real financial data in the prototype.

## Accounting controls designed into the schema
- South African Rand is represented in integer cents, avoiding floating-point rounding.
- Double-entry journal structure: every posted journal must have at least two lines and total debits must equal total credits.
- Posted journals are immutable. Corrections use a separate reversal entry; posted journals and their lines cannot be deleted or edited.
- Financial periods can be locked to prevent later postings into closed periods.
- Budgets are linked to periods, funds and expense accounts, with approval status and an exception register for overspending.
- Receivables and payables are separate from actual cash receipts and payments. Settlements allocate cash against the relevant outstanding account.
- Evidence files are represented by private storage metadata; actual evidence must be stored in a private R2 bucket and served only after authorization.
- Audit events are append-only and record actor, action, affected record and before/after state.

## Roles to enforce in the API
- `admin`: manage users, roles, periods, chart of accounts and all finance records.
- `finance_manager`: create budgets, parties, invoices, bills, receipts/payments and reconciliation drafts.
- `approver`: approve budgets, journals, exceptions and reconciliations; must not approve their own submissions.
- `auditor`: read-only access to ledgers, reports, evidence and audit events.
- `member`: no general finance access; may submit expense claims/evidence only through a separately permissioned workflow.

Role names in the database are not a substitute for server-side authorization. Every API route must check the session and permission before reading or writing records.

## D1 setup
1. In Cloudflare Dashboard, open **Workers & Pages → D1 SQL Database** and create a database named `green-bell-finance`.
2. Open the database's SQL console and apply `migrations/0001_financial_control.sql`, or use the Wrangler migration command if you work from a terminal.
3. In the Green Bell Pages project, add a D1 binding named `DB` pointing to `green-bell-finance`.
4. Deploy the Pages Functions only after the binding and authentication middleware are configured.
5. Create the first admin through a one-time, server-side bootstrap process. Never commit passwords, session secrets, API keys or private VAPID keys to GitHub.

## Important production work still required
- Implement secure account invitation, password hashing, login, session rotation, logout, CSRF protection and rate limiting.
- Implement role-checked Pages Functions for every finance operation. Never trust a user ID, role, amount, approval or audit actor supplied by the browser.
- Post a transaction, journal lines, related invoice/payment allocation and audit event atomically in a D1 batch/transaction.
- Store evidence in a private R2 bucket; validate file type and size, calculate a SHA-256 digest, and record metadata.
- Build approval queues with separation of duties and prevent self-approval.
- Add bank statement import/reconciliation and monthly financial reporting.
- Replace the current localStorage finance prototype with API calls only after these services are deployed and tested.
- Add backup/restore and retention procedures, plus independent accounting review.

## Compliance note
This is an operational control design, not a certification of compliance with South African tax, NPO, grant-funder or accounting requirements. Have the chart of accounts, reporting basis, approval thresholds, retention policy and statutory reporting requirements reviewed by the organisation's accountant or independent reviewer before live use.


## Isolated finance section

The finance system is intended to run in a separate restricted area at `/workspace/finance-admin/`. Apply `migrations/0002_finance_access_isolation.sql` after migration 0001. It adds explicit finance access grants and report-export audit records.

Finance access is not inherited from ordinary workspace roles. Even an ordinary workspace administrator must be denied unless they have an active finance grant. The database permits only one active finance operator; explicitly granted finance viewers are read-only. The full-system PDF is generated server-side and downloaded only after the same finance authorization check. See [financial-control-isolation.md](financial-control-isolation.md) for the complete access and PDF requirements.

Do not use the existing browser-local `/workspace/finance/` prototype for real records. The isolated section is not live until D1, authentication, authorization middleware, finance APIs, private report/evidence storage and server-side PDF generation are deployed and tested.
