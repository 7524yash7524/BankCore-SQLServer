# BankCore: Banking & Transaction Analytics in SQL Server

[![sql-integrity](https://github.com/7524yash7524/BankCore-SQLServer/actions/workflows/sql.yml/badge.svg)](https://github.com/7524yash7524/BankCore-SQLServer/actions/workflows/sql.yml)

A banking database built in T-SQL: double-entry ledger, concurrency-safe money transfers, audit triggers, covering indexes, and analytics on **100,000+ synthetic transactions**. SQL only, no application code.

**Author:** Yash Chitransh, M.Sc. Mathematics & Scientific Computing, NIT Warangal. [LinkedIn](https://www.linkedin.com/in/yash-chitransh-4b108b2aa)

## At a glance

- **Ledger you can trust:** every successful transaction has exactly two entries and total debits equal total credits. A trigger (`trg_Transactions_ValidatePosting`) enforces this in the database, not only in the procedure.
- **Safe transfers:** `usp_TransferMoney` locks both account rows with `UPDLOCK, HOLDLOCK` in a fixed order, so two concurrent transfers cannot both spend the same balance.
- **Audit trail:** triggers record insert, update and delete actions on `Transactions`, `Accounts` and `Loans`.
- **Analytics:** monthly summaries, customer ranking, branch performance and loan portfolio views, using CTEs, `RANK`, `DENSE_RANK`, `LAG` and running totals (`sql/10_Analytics.sql`).
- **Performance work:** scan baselines vs. covering indexes, and a ledger-derived balance view vs. a refreshed snapshot with a reconciliation view (`sql/12_Performance_Analysis.sql`).
- **Integrity tests:** `sql/11_Testing_And_Integrity.sql`.

**Quick look without running anything:** read `sql/06_Create_Transaction_Procedure.sql` (transfer procedure), `sql/07_Create_Audit_Trigger_Views_Indexes.sql` (triggers, views, indexes) and `sql/10_Analytics.sql`.

> All data is synthetic. This is a learning and demo project, not production banking software.

## Overview

BankCore is a SQL-only banking and transaction analytics DBMS project. It models customers, branches, employees, accounts, loans, loan payments, financial transactions, double-entry ledger entries, and audit logs.

The project demonstrates:

- Relational database design and normalization
- Primary/foreign/unique/check/default constraints
- Referential integrity
- Double-entry accounting
- ACID transaction processing with concurrency-safe locking
- Stored procedures with `UPDLOCK`/`HOLDLOCK` account-row serialization
- Posting-state ledger validation and audit logging across banking-critical tables
- Views
- CTEs and window functions
- Covering indexes, execution-plan analysis, and snapshot-vs-ledger performance comparison
- Synthetic data generation at 100K+ transaction scale
- Customer, branch, transaction and loan analytics
- Potential-anomaly screening

> **Academic/demo system only:** all data is synthetic. It is not production banking software and contains no real customer or banking data.

## Technology

| Component | Choice |
|---|---|
| Database | Microsoft SQL Server |
| Recommended client | SQL Server Management Studio (SSMS) |
| Language | T-SQL |
| Frontend | SQL only |
| Data | Synthetic |
| Scale | 100,000+ transactions |
| Compatible with | SQL Server 2017+ |

SQL Server Express is sufficient for the included dataset.

## Database Architecture

```text
CUSTOMERS ───────< ACCOUNTS >─────── BRANCHES
    │                 │                  │
    │                 │                  └──< EMPLOYEES
    │                 │
    │                 └────< TRANSACTION_ENTRIES >──── TRANSACTIONS
    │
    └──────────────< LOANS >──────────< LOAN_PAYMENTS
```

### Main relationships

- One customer → many accounts
- One branch → many accounts
- One branch → many employees
- One customer → many loans
- One loan → many loan payments
- One account → many transaction entries
- One transaction → multiple transaction entries

## Double-entry ledger

A transfer of ₹10,000 is represented as:

```text
Transaction #12345
    Account A  DEBIT   ₹10,000
    Account B  CREDIT  ₹10,000
```

The project validates the invariant:

```text
Total Debits = Total Credits
```

Balances are derived from successful ledger entries:

```text
Balance = SUM(CREDITS) - SUM(DEBITS)
```

## Folder structure

```text
bankcore-sqlserver/
│
├── README.md
├── sql/
│   ├── 01_Create_Database.sql
│   ├── 02_Create_Tables.sql
│   ├── 03_Seed_Branches_Customers.sql
│   ├── 04_Seed_Employees_Accounts_Loans.sql
│   ├── 05_Create_Ledger_And_Balance_View.sql
│   ├── 06_Create_Transaction_Procedure.sql
│   ├── 07_Create_Audit_Trigger_Views_Indexes.sql
│   ├── 08_Generate_Opening_Balances.sql
│   ├── 09_Generate_100K_Transactions.sql
│   ├── 10_Analytics.sql
│   ├── 11_Testing_And_Integrity.sql
│   └── 12_Performance_Analysis.sql
│
├── docs/
│   ├── ER_Diagram.md
│   ├── Relational_Schema.md
│   └── Project_Report_Outline.md
│
├── data/
│   └── Dataset_Generation_Notes.md
│
└── screenshots/
    └── README.md
```

## Execution order

Run these scripts in SSMS in this exact order:

1. `01_Create_Database.sql`
2. `02_Create_Tables.sql`
3. `03_Seed_Branches_Customers.sql`
4. `04_Seed_Employees_Accounts_Loans.sql`
5. `05_Create_Ledger_And_Balance_View.sql`
6. `06_Create_Transaction_Procedure.sql`
7. `07_Create_Audit_Trigger_Views_Indexes.sql`
8. `08_Generate_Opening_Balances.sql`
9. `09_Generate_100K_Transactions.sql`
10. `10_Analytics.sql`
11. `11_Testing_And_Integrity.sql`
12. `12_Performance_Analysis.sql`

**Important:** Script 01 intentionally recreates `BankCore`. Do not run it against a database containing data you want to keep.

## Automated checks

On every push, GitHub Actions starts a fresh SQL Server 2022 container, runs scripts 01 to 12 in order, and then runs [`ci/assert_integrity.sql`](ci/assert_integrity.sql). Any error stops the build. The checks:

| Check | What must hold |
|---|---|
| Volume | At least 107,500 transactions (7,500 opening + 100,000 generated) |
| Double entry | Every successful transaction has exactly one debit and one credit, and they balance |
| Failed transactions | No ledger entries on FAILED or REVERSED transactions |
| Orphans | No accounts without a customer, no entries without a transaction |
| Balances | No negative customer balances; the balance snapshot matches the ledger |
| Valid transfer | `usp_TransferMoney` moves exactly the amount, once (rolled back after) |
| Overdraft | Refused with error 50005, and nothing is written |
| Posting trigger | Rejects debit ≠ credit (50301), a posting without exactly two entries (50300), and entries on a failed transaction (50302) |

Latest run: all 13 checks passed on 107,501 transactions; the 100,000-row generator takes about two minutes.

To run the same checks locally, run `ci/assert_integrity.sql` in SSMS after script 12.

## Expected dataset

| Entity | Target |
|---|---:|
| Branches | 10 |
| Regular customers | 5,000 |
| System customer | 1 |
| Regular accounts | 7,500 |
| System account | 1 |
| Employees | 100 |
| Loans | 1,000 |
| Loan payments | 12,000 |
| Opening transactions | 7,500 |
| Generated transactions | 100,000 |
| Total transactions | 107,500+ |
| Ledger entries | 200,000+ |

## Advanced SQL topics demonstrated

### DDL / integrity
- `CREATE DATABASE`
- `CREATE TABLE`
- `PRIMARY KEY`
- `FOREIGN KEY`
- `UNIQUE`
- `CHECK`
- `DEFAULT`

### T-SQL
- Stored procedures
- `TRY...CATCH`
- `THROW`
- `BEGIN TRANSACTION`
- `COMMIT`
- `ROLLBACK`
- Triggers
- Views
- Temporary tables

### Analytics
- CTEs
- `GROUP BY`
- `HAVING`
- `CASE`
- Subqueries
- `RANK`
- `DENSE_RANK`
- `ROW_NUMBER`
- `LAG`
- `LEAD`
- Running totals
- Month-over-month analysis

### Performance
- Nonclustered indexes
- `SET STATISTICS IO ON`
- `SET STATISTICS TIME ON`
- Actual Execution Plan
- Scan vs seek discussion

## Design decisions

### 1. Concurrency-safe money transfers
`usp_TransferMoney` locks the source and destination account rows with `UPDLOCK, HOLDLOCK` in deterministic `AccountID` order. This prevents two concurrent transfers from both reading the same stale balance and overspending the source account. The procedure calculates the source balance from successful ledger entries while those account-row locks are held.

### 2. Database-level ledger invariant
Transactions use a posting lifecycle: `PENDING` → `SUCCESS`. Ledger entries are inserted while the transaction is pending, and `trg_Transactions_ValidatePosting` allows the transition to `SUCCESS` only when there are exactly two entries and total debits equal total credits. `FAILED` and `REVERSED` transactions cannot have ledger entries.

The bulk generator follows the same lifecycle instead of bypassing the invariant. This is stronger than relying only on application/procedure logic.

### 3. Stronger banking audit coverage
Audit triggers now cover `Transactions`, `Accounts`, and `Loans`, including INSERT/UPDATE/DELETE actions. Transaction status changes are recorded, and separate triggers avoid ambiguous action labels for mixed DML statements.

### 4. Real performance evidence
`12_Performance_Analysis.sql` contains controlled scan baselines and indexed versions for transaction search and account-history queries. Run with Actual Execution Plan (`Ctrl+M`) plus `STATISTICS IO/TIME`, then record the actual logical reads, CPU time, elapsed time, and seek/scan operators in the report. No benchmark numbers are fabricated in this repository.

### 5. Covering indexes
`TransactionEntries` has covering indexes for both account-history/balance access and transaction-entry lookup. The transaction date/status index uses `(TransactionStatus, TransactionDate)` so the common equality + date-range + ordering pattern has an appropriate access path.

### 6. Balance snapshot architecture
`vw_AccountBalances` remains the authoritative ledger-derived balance. `AccountBalanceSnapshot` is an optional read-optimized snapshot refreshed by `usp_RefreshAccountBalanceSnapshot`, with `vw_AccountBalanceReconciliation` comparing snapshot and ledger balances. This demonstrates how a larger system can avoid aggregating the entire ledger on every balance read without making the snapshot the source of truth.

## Important execution note
Run all SQL files in numeric order. In particular, `07_Create_Audit_Trigger_Views_Indexes.sql` must run **before** `08_Generate_Opening_Balances.sql` and `09_Generate_100K_Transactions.sql`, because the posting-validation trigger is part of the database integrity layer used by those scripts.

## Performance measurements
After running `12_Performance_Analysis.sql`, add a small table to your report with your actual SSMS results:

| Test | Plan | Logical Reads | CPU ms | Elapsed ms |
|---|---|---:|---:|---:|
| Transaction search — scan baseline | Scan | record from SSMS | record | record |
| Transaction search — indexed | Seek/Scan | record from SSMS | record | record |
| Account history — scan baseline | Scan | record | record | record |
| Account history — covering index | Seek | record | record | record |
| Ledger balance — authoritative | Aggregate | record | record | record |
| Snapshot balance — read optimized | Seek/scan | record | record | record |

Do not fill this table with invented values.

## Known academic/demo limitations
- The database uses synthetic data and is not a production core-banking platform.
- SQL Server Express resource limits may affect very large workloads.
- The ledger is authoritative; the balance snapshot must be refreshed/reconciled after bulk data loads.
- The transaction anomaly queries identify patterns for review; they do not prove fraud.
