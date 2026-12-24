# Green Bell NPC — Isolated Financial Control Section

## Required separation

The financial-control system is a separate, restricted area of the workspace. It is not part of the normal member/admin information area and must not appear in normal account navigation.

- Dedicated route: `/workspace/finance-admin/`.
- One active finance operator account only. This account can enter and manage the financial records.
- A separately maintained allowlist of finance viewers. Only explicitly granted viewer accounts can open financial dashboards and reports.
- Ordinary workspace accounts, including ordinary workspace administrators, receive no finance access by default.
- The finance operator and finance viewers use the same isolated financial section, but viewers are read-only.
- The finance section has its own dashboard, records, audit history and report centre.
- A full-system PDF export is generated from server-side records and is available only after finance authorization. It is not placed in the normal workspace downloads or public files.

## Access enforcement

The migration `0002_finance_access_isolation.sql` adds `finance_access_grants` and `finance_report_exports`.

The database enforces at most one active `operator` grant. Viewer grants can be added or revoked individually. Email addresses supplied later must be resolved to invited/active workspace accounts before a grant is created.

Every finance API request must:
1. Validate the authenticated server-side session.
2. Look up an active `finance_access_grants` row for that user.
3. Deny access if no active grant exists, even if the user has the ordinary workspace `admin` role.
4. Permit writes only to the operator; viewers are read-only.
5. Apply the same checks to PDF generation, PDF download, evidence-file access, exports, search, and audit endpoints.
6. Record grants, revocations, data changes and report exports in the append-only audit log.

Do not rely on hiding navigation links or client-side JavaScript checks. They are not security boundaries. Finance endpoints and file downloads must independently enforce authorization.

## PDF report centre

The dedicated section should provide:
- Full-system PDF: financial overview, income/receipts, expenditure, budget-versus-actual, receivables, payables/creditors, settlements, bank reconciliation status and audit activity.
- Period-specific PDF exports.
- Report generation timestamp, reporting period, currency (ZAR), and generated-by account.
- A report export audit record and integrity hash.
- Private storage only; downloads require a fresh authorization check. No public or guessable file URLs.

The full-system PDF must be generated from the backend database, not from browser localStorage or values supplied by the browser.

## Route and interface

Create a separate finance landing page at `/workspace/finance-admin/` with its own navigation:
- Overview
- Transactions and ledger
- Budgets
- Receivables
- Creditors / payables
- Settlements
- Evidence
- Audit trail
- PDF reports
- Access management (operator only)

Do not add a link to this area in ordinary member navigation. A link may be provided separately to authorized finance users once the authentication/API layer is live.

## Status and safe rollout

This is the access-control design and database migration only. It is not yet live authentication or a secure deployed finance system. The existing `/workspace/finance/` page remains a browser-local prototype and must not be used for real financial records.

Before live use:
1. Apply migrations 0001 and 0002 to the D1 database.
2. Configure the D1 binding and private R2 evidence/report bucket.
3. Implement secure login/session handling and server-side finance authorization.
4. Build finance-only Pages Functions; every endpoint must check the finance grant.
5. Build the separate finance-admin interface and backend-generated PDF service.
6. Test with one operator, at least two viewer accounts, an ordinary workspace admin and a member. Confirm all ordinary accounts are denied.
7. Only then migrate the finance UI from localStorage to the API and enter real records.

The design supports restricted access and traceability, but does not itself certify statutory or accounting compliance. Have the final controls and reports reviewed by the organisation's accountant or independent reviewer.
