# Decision Convergence Playbook

[한국어](decision-convergence-playbook.md)

This playbook describes how independent team/AI interpretations (`interpretation`) converge into binding operational decisions (`official_decision`) without overwriting L1/L2 shared facts.

## Core Principles

1. **Interpretations are not facts**: Each department/AI's interpretation has different purposes, criteria, and contexts. Do not average them or promote one interpretation to shared fact.
2. **Decisions do not transfer interpretation ownership**: An official decision "adopts" an interpretation; it does not delete or overwrite the interpretation.
3. **Decision existence ≠ content validity**: A committee decision does not prove its content is technically correct.
4. **Decision existence ≠ execution authority**: Decision records and execution permissions are separate.

## Convergence Workflow

```
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│   Register      │───▶│   Propose       │───▶│   Adopt         │
│  Interpretation │    │  Convergence    │    │   Decision      │
│  (independent)  │    │   (proposed)    │    │   (accepted)    │
└─────────────────┘    └─────────────────┘    └─────────────────┘
        │                      │                      │
        │                      ▼                      ▼
        │              ┌───────────────┐      ┌───────────────┐
        └──────────────│   Reject/Hold │      │ Official      │
                       │  (rejected)   │      │ decision_event│
                       └───────────────┘      └───────────────┘
```

### Step 1: Register Interpretation (Independent)

Each department/AI registers interpretations independently.

```json
{
  "id": "interp-prod-001",
  "entity_ids": ["equipment-001"],
  "statement": "40-minute outage creates high delivery risk",
  "purpose": "delivery_risk",
  "criteria": "Same-day delivery commitment vs production delay",
  "author_department": "production",
  "information_type": "reviewed_assessment",
  "verification_status": "unverified",
  "convergence_status": "independent"
}
```

### Step 2: Propose Convergence (Proposed)

The Domain Steward or authorized party proposes an interpretation as an official decision candidate.

```sql
UPDATE interpretation
SET convergence_status = 'proposed',
    attributes = attributes || '{"proposed_by": "domain_steward_01", "proposed_at": "2026-01-10T14:00:00Z"}'
WHERE id = 'interp-prod-001';
```

### Step 3: Conflict Review

Compare with other interpretations for the same entity.

| Interpretation | Dept | Purpose | Conclusion | Criteria |
|---|---|---|---|---|
| interp-prod-001 | Production | delivery_risk | High risk | Same-day delivery |
| interp-maint-001 | Maintenance | recurrence_risk | Undetermined | 30-day history needed |

**Conflict Resolution Rules:**
- Different purposes are not conflicts: preserve each as independent assessments
- Same purpose with different conclusions: compare criteria/evidence → Domain Steward mediation

### Step 4: Adopt Decision (Accepted)

The authorized party adopts the interpretation as an official decision.

```sql
-- 1. Create decision
INSERT INTO decision_event (
    id, entity_ids, decision_type, decision_statement,
    rationale, authority, authority_level,
    effective_from, decided_at, ttl_days, auto_expire
) VALUES (
    'decision-delivery-001',
    ARRAY['order-001', 'equipment-001'],
    'risk_assessment',
    'ORD-2026-0110-001 classified as high delivery risk due to 40-minute outage',
    'Production team assessment based on same-day commitment',
    'Operations Committee',
    'committee',
    NOW(), NOW(), 7, TRUE  -- Auto-expire after 7 days, requires re-review
);

-- 2. Update interpretation status
UPDATE interpretation
SET convergence_status = 'accepted',
    converged_to_decision = 'decision-delivery-001'
WHERE id = 'interp-prod-001';
```

## Per-Workflow Default Reference Contracts

| Workflow | Consumes | Prohibited |
|---|---|---|
| Automated reordering | `official_decision` (verified/in_review) | Raw `interpretation` |
| Equipment restart | `official_decision` + `execution_event` confirmation | Wiki summary only |
| Inventory adjustment | `execution_result` (verified) | Unverified `hypothesis` |
| Risk reporting | `official_decision` or explicitly cited `interpretation` (with attribution) | Mixed undifferentiated assessments |

**Example: Automated Reordering System**

```sql
-- Correct: Query only valid official decisions
SELECT d.decision_statement, d.authority
FROM decision_event d
WHERE 'product-001' = ANY(d.entity_ids)
  AND d.decision_type = 'reorder_trigger'
  AND d.superseded_by IS NULL
  AND (d.effective_to IS NULL OR d.effective_to > NOW())
  AND d.verification_status IN ('verified', 'in_review');

-- Prohibited: Directly consume raw interpretations
-- SELECT * FROM interpretation WHERE purpose = 'stock_level'; -- Prohibited
```

## Conflict Escalation RACI

| Role | R(Responsible) | A(Accountable) | C(Consulted) | I(Informed) |
|---|---|---|---|---|
| **Domain Steward** | Identify conflicts, compare criteria, draft mediation | | | |
| **Data Owner** | | Approve definition changes | Impact scope | |
| **Business Authority** | | Adopt official decisions | | |
| **Related Departments** | | | Provide interpretation evidence | Decision outcomes |
| **AI/Systems** | | | | Await automated processing |

### Escalation Thresholds

| Condition | Threshold | Escalate To |
|---|---|---|
| Conflicting interpretations (same purpose) | 2+ | Domain Steward |
| Interpretation pending time | 24 hours | Domain Steward → Business Authority |
| Decision pending time | 48 hours | Business Authority → Executive Committee |
| High-risk decision | `risk_level = 'high'` | Immediate Committee |

### SLA and Resolution Criteria

| Priority | First Response | Resolution Target | Resolution Criteria |
|---|---|---|---|
| Critical (production down) | 1 hour | 4 hours | Decision adopted or interim measure |
| High (delivery risk) | 4 hours | 24 hours | Decision adopted |
| Normal | 24 hours | 72 hours | Decision adopted or hold reason |
| Low | 72 hours | 1 week | Decision or closure |

## TTL/Expiration and Automatic Re-Review

### Decision TTL Configuration

```sql
-- Decision that auto-expires after 7 days
INSERT INTO decision_event (
    id, decision_type, decision_statement,
    ttl_days, auto_expire, effective_from
) VALUES (
    'decision-temp-001', 'temporary_measure',
    'Temporary production adjustment',
    7, TRUE, NOW()
);
```

### Automatic Re-Review Triggers

| Trigger | Condition | Re-Review Deadline |
|---|---|---|
| TTL expiry | `effective_from + ttl_days < NOW()` | 7 days before expiry |
| L1 source correction | Referenced source_record changed | 24 hours |
| L2 definition change | semantic_context model_version changed | 48 hours |
| Parent decision change | Decision in supersedes chain changed | 24 hours |

### Re-Review Queue Processing

```sql
-- Query pending re-reviews
SELECT * FROM pending_re_reviews
WHERE urgency IN ('overdue', 'urgent')
ORDER BY due_at;

-- Complete re-review
UPDATE re_review_queue
SET completed_at = NOW(),
    resolution = 'renewed',  -- or 'expired', 'corrected', 'dismissed'
    notes = 'Reviewed by domain steward, decision renewed for 7 days'
WHERE id = 123;
```

## Audit Trail

All convergence processes are recorded in `audit_log`:

- Interpretation registration
- Convergence status changes (independent → proposed → accepted/rejected)
- Decision creation/modification/supersession
- Re-review completion

```sql
SELECT 
    table_name,
    record_id,
    operation,
    old_values->>'convergence_status' as old_status,
    new_values->>'convergence_status' as new_status,
    changed_by,
    changed_at
FROM audit_log
WHERE table_name = 'interpretation'
  AND new_values->>'convergence_status' IS DISTINCT FROM old_values->>'convergence_status'
ORDER BY changed_at DESC;
```

## Related Documentation

- [Data Governance](data-governance.md): Separate change paths
- [PostgreSQL Reference Implementation](../examples/manufacturing-postgres/README.en.md): DDL and examples
- [Security/ACL and Action Contract](security-acl-action-contract.en.md): Execution authority separation
