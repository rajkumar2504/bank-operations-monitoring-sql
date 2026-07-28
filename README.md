# Bank Operations Monitoring — SQL Project

A SQL project simulating the day-to-day work of a **Banking Operations team**:
processing payments, tracking SLAs, resolving client queries, running control
checks, and reporting on operational health. Built to mirror the
responsibilities in an **Operations Apprentice** role at a global bank.

## Why this project

Most "bank SQL projects" stop at customers/accounts/transactions. This one
adds the **operations layer** that actually reflects what an Ops team does
day to day: did the payment settle on time, did anything fail, is a client
still waiting on a resolution, and does the money reconcile.

## Files

### MySQL (recommended if you're using MySQL Workbench / MySQL CLI)

| File | Purpose |
|---|---|
| `01_schema_mysql.sql` | Full schema, MySQL/MariaDB syntax |
| `02_sample_data_mysql.sql` | Plain INSERT-statement dump — just run it, no Python needed |
| `02_generate_data_mysql.py` | Alternative: regenerates the data via Python/Faker if you want to change volumes or randomise differently (edit `DB_CONFIG` at the top first) |
| `03_ops_queries_mysql.sql` | The 16 analytical queries, MySQL syntax (`TIMESTAMPDIFF`, `YEARWEEK` instead of SQLite's `JULIANDAY`/`STRFTIME`) |

**Quick start:**
```bash
mysql -u root -p -e "CREATE DATABASE bank_ops;"
mysql -u root -p bank_ops < 01_schema_mysql.sql
mysql -u root -p bank_ops < 02_sample_data_mysql.sql
mysql -u root -p bank_ops < 03_ops_queries_mysql.sql   # or run queries individually
```
All schema, data, and queries above have been tested end-to-end against a real MySQL/MariaDB server.

### SQLite / Postgres (original version)

| File | Purpose |
|---|---|
| `01_schema.sql` | Full schema (PostgreSQL-flavoured DDL) |
| `02_generate_data.py` | Generates sample data into `bank_ops.db` (SQLite) |
| `03_ops_queries.sql` | Same 16 queries, SQLite syntax |
| `bank_ops.db` | Ready-to-query SQLite database |

## Schema overview

**Core banking:** `customers`, `accounts`, `branches`, `loans`
**Operations layer:** `payment_instructions` → `transactions` (status,
processing time, expected vs actual settlement), `sla_targets`,
`exceptions_log`, `client_queries`, `control_checks`, `audit_log`,
`employees`

## How each query maps to the job

**Complete transactions accurately and on time**
- SLA breach detection (expected vs actual settlement date)
- Daily processing volume by status
- Average processing time vs SLA target, by payment type

**Monitor performance & customer service standards**
- Query resolution time and satisfaction score by query type
- Queries open past 48 hours (breach candidates)
- Employee-level handling volume and satisfaction

**Track key metrics for reporting**
- Daily ops dashboard (volume, failure rate, value processed)
- Running cumulative transaction volume (window function)
- Branches ranked by exception rate (`RANK()` window function)

**Support managers meeting payment obligations**
- Overdue payment obligations not yet settled
- High-value payments still pending, at risk of missing cutoff

**Operational risk, controls & regulatory requirements**
- Control checks with discrepancies, by amount
- Large transactions above a reporting threshold (AML-style flagging)
- Exceptions open longer than 24 hours

**Continuous improvement**
- Root-cause breakdown of exceptions (biggest lever for improvement)
- Weekly exception rate trend (is it going up or down?)

## Running it — MySQL

```bash
mysql -u root -p -e "CREATE DATABASE bank_ops;"
mysql -u root -p bank_ops < 01_schema_mysql.sql
mysql -u root -p bank_ops < 02_sample_data_mysql.sql
```
Then open `03_ops_queries_mysql.sql` in MySQL Workbench (or `mysql -u root -p bank_ops < 03_ops_queries_mysql.sql` from the CLI) and run the queries.

Want different data volumes or re-randomised data? Edit `DB_CONFIG` at the
top of `02_generate_data_mysql.py`, then:
```bash
pip install pymysql faker
python 02_generate_data_mysql.py
```

## Running it — SQLite (no server needed)

```bash
pip install faker
python 02_generate_data.py      # builds bank_ops.db
sqlite3 bank_ops.db < 03_ops_queries.sql   # or open in DBeaver/DB Browser for SQLite
```

## Possible extensions

- A stored procedure for atomic fund transfers (debit + credit in one
  transaction, rollback on failure)
- A trigger that auto-inserts into `exceptions_log` when a transaction's
  status flips to `Failed`
- A Python/Power BI dashboard on top of the daily ops metrics view
- A `vw_daily_ops_dashboard` view wrapping query 3a for direct BI connection
