# PostgreSQL Manufacturing Reference Implementation

[한국어](README.md)

This directory provides a **synthetic example** implementing the `Product–Warehouse–Order–Inventory Event` domain and 40-minute equipment outage scenario in PostgreSQL. All data and IDs are synthetic; no real system connections are made.

## Structure

| File | Description |
| --- | --- |
| `001_schema.sql` | Table DDL, CHECK constraints, RLS policies |
| `002_seed_data.sql` | Synthetic seed data |
| `003_verification_queries.sql` | Verification and demo queries |
| `004_migration_up.sql` | Schema version 1.0 → 1.1 migration |
| `005_migration_down.sql` | Schema version 1.1 → 1.0 rollback |

## Table Roles

Following roles defined in `prompts/postgresql-setup.md`:

- **`source_record`**: L1 source records (sensor logs, ERP events, etc.)
- **`entity`**: L2 shared entities (product, warehouse, order, equipment)
- **`entity_link`**: Source ID ↔ canonical L2 entity ID mapping
- **`assertion`**: Claim records (5 information_type × 4 verification_status)
- **`interpretation`**: Department/AI interpretations (never overwrites shared facts)
- **`decision_event`**: Official decision records
- **`execution_event`**: Execution result records
- **`ontology_schema_version`**: Schema version tracking

## Core Design

### Bitemporal Tracking

All tables separate two time axes:
- **`occurred_at`**: When the event actually occurred
- **`recorded_at`**: When the event was recorded in the system

This enables late-arriving data handling, retroactive corrections, and audit trails.

### 5×4 Independent Axes CHECK Constraints

`information_type` and `verification_status` are independent axes:

```sql
CHECK (information_type IN ('observation', 'hypothesis', 'reviewed_assessment', 'official_decision', 'execution_result'))
CHECK (verification_status IN ('unverified', 'in_review', 'verified', 'disputed'))
```

All 20 combinations are permitted. `verified` status requires `verification_evidence`.

### Cross-System Entity Resolution

The `entity_link` table maps IDs from multiple source systems to canonical L2 entity IDs:

```sql
-- ERP's 'PRD-001' and WMS's 'ITEM-001' are the same product 'product-001'
INSERT INTO entity_link (source_system, source_id, entity_id, entity_type)
VALUES ('erp', 'PRD-001', 'product-001', 'product'),
       ('wms', 'ITEM-001', 'product-001', 'product');
```

## Running

### Prerequisites

- PostgreSQL 14 or later
- psql client

### Installation and Execution

```bash
# Create database
createdb manufacturing_demo

# Create schema
psql -d manufacturing_demo -f 001_schema.sql

# Insert seed data
psql -d manufacturing_demo -f 002_seed_data.sql

# Run verification queries
psql -d manufacturing_demo -f 003_verification_queries.sql
```

### Using Docker

```bash
docker run --name pg-demo -e POSTGRES_PASSWORD=demo -d postgres:14
docker exec -i pg-demo psql -U postgres -c "CREATE DATABASE manufacturing_demo;"
docker exec -i pg-demo psql -U postgres -d manufacturing_demo < 001_schema.sql
docker exec -i pg-demo psql -U postgres -d manufacturing_demo < 002_seed_data.sql
docker exec -i pg-demo psql -U postgres -d manufacturing_demo < 003_verification_queries.sql
```

## Verification

`003_verification_queries.sql` verifies:

1. 5×4 independent combinations
2. Bitemporal query examples
3. Entity Resolution lookups
4. Separation of interpretations and decisions
5. RLS policy behavior

## Migrations

Version-controlled schema changes:

```bash
# Upgrade 1.0 → 1.1
psql -d manufacturing_demo -f 004_migration_up.sql

# Rollback 1.1 → 1.0
psql -d manufacturing_demo -f 005_migration_down.sql
```

## Security

- **RLS policies**: L1 source data has role-based access control
- **Sensitive column masking**: Columns that may contain PII are masked via views
- **Audit log**: All changes are recorded in the `audit_log` table

See [Security/ACL documentation](../../docs/security-acl-action-contract.en.md) for details.

## Limitations

- This example targets a single PostgreSQL instance
- Real CDC/ETL integration requires separate implementation
- High availability, sharding, and replication are out of scope
- Synthetic data requires separate business meaning verification
