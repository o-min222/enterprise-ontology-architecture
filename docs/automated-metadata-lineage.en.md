# Frictionless Automated Metadata & Lineage Capture Patterns

[한국어](automated-metadata-lineage.md)

This document addresses manual metadata fatigue by clearly distinguishing what systems capture automatically versus where humans must intervene.

## Automatic vs Manual Boundaries

| Field | Auto-Capture | Human Intervention | Notes |
|---|---|---|---|
| `source_refs` | CDC/ETL pipelines | Manual entry sources | Only system-integrated sources auto-captured |
| `recorded_at` | System timestamp | Not needed | Always automatic |
| `occurred_at` | When source system provides | NULL if not provided | No guessing |
| `pipeline_run_id` | Pipeline execution ID | Not needed | CDC/ETL automatic |
| `schema_version` | Migration tools | Not needed | Auto-tracked |
| `author_or_model` | AI/system ID | Human authorship | System defaults |
| `information_type` | System defaults | On promotion/change | No auto-promotion |
| `verification_status` | Default `unverified` | `verified`/`disputed` | Human-only promotion |
| `verification_evidence` | Not needed | Required for `verified` | Human responsibility |

## CDC/ETL Auto-Capture Patterns

### Debezium (CDC) Integration

```json
{
  "source": {
    "connector": "postgresql",
    "db": "erp_production",
    "table": "inventory_transactions",
    "snapshot": false
  },
  "transform": {
    "type": "ontology-enrichment",
    "config": {
      "auto_fields": {
        "source_system": "${source.db}",
        "source_id": "${payload.transaction_id}",
        "recorded_at": "${kafka.timestamp}",
        "occurred_at": "${payload.transaction_time}",
        "pipeline_run_id": "${debezium.lsn}",
        "collector": "debezium-postgres-${version}",
        "collection_method": "cdc"
      },
      "default_classification": {
        "information_type": "observation",
        "verification_status": "unverified",
        "author_or_model": "cdc-integration-v1"
      }
    }
  }
}
```

### dbt Model Lineage Capture

```yaml
# dbt_project.yml
models:
  manufacturing:
    +meta:
      ontology:
        auto_capture:
          - source_refs  # Automatically track upstream models
          - schema_version
          - pipeline_run_id
        default_type: "observation"
        default_status: "unverified"
        author_model: "dbt-{{ run_started_at }}"
```

```sql
-- models/staging/stg_inventory_events.sql
{{
  config(
    materialized='incremental',
    meta={
      'ontology_source_refs': [
        {'source_id': 'erp.inventory_transactions', 'source_version': '{{ var("erp_schema_version") }}'}
      ],
      'pipeline_run_id': '{{ invocation_id }}'
    }
  )
}}

SELECT
  transaction_id,
  product_id,
  warehouse_id,
  quantity_change,
  transaction_time as occurred_at,
  CURRENT_TIMESTAMP as recorded_at,
  '{{ invocation_id }}' as pipeline_run_id,
  'dbt-stg-inventory' as author_or_model,
  'observation' as information_type,
  'unverified' as verification_status
FROM {{ source('erp', 'inventory_transactions') }}
{% if is_incremental() %}
WHERE transaction_time > (SELECT MAX(occurred_at) FROM {{ this }})
{% endif %}
```

### OpenLineage Metadata Collection

```json
{
  "eventType": "COMPLETE",
  "eventTime": "2026-01-10T10:00:00Z",
  "run": {
    "runId": "run-20260110-001",
    "facets": {
      "ontologyCapture": {
        "_producer": "openlineage-ontology-integration",
        "_schemaURL": "https://example.com/ontology/lineage-facet.json",
        "capturedFields": {
          "source_refs": [
            {
              "source_id": "erp.inventory_transactions",
              "locator": "postgres://erp/public/inventory_transactions",
              "source_version": "2026-01-10T09:55:00Z",
              "accessed_at": "2026-01-10T10:00:00Z",
              "availability": "available"
            }
          ],
          "pipeline_run_id": "run-20260110-001",
          "schema_version": "1.0",
          "recorded_at": "2026-01-10T10:00:00Z"
        }
      }
    }
  },
  "job": {
    "namespace": "manufacturing",
    "name": "inventory-sync"
  }
}
```

## AI Agent Default Patterns

### System-Enforced Defaults for AI-Generated Assertions

```python
class OntologyAssertionDefaults:
    """Defaults applied when AI agents generate assertions"""
    
    SYSTEM_ENFORCED = {
        # Always auto-set (AI cannot change)
        "recorded_at": lambda: datetime.utcnow().isoformat(),
        "schema_version": "1.0",
    }
    
    AI_DEFAULTS = {
        # Defaults for AI generation (human can promote)
        "information_type": "hypothesis",  # AI inference defaults to hypothesis
        "verification_status": "unverified",
        "author_or_model": None,  # Filled with model ID at call time
    }
    
    HUMAN_ONLY = {
        # Only humans can set
        "verified": ["verification_evidence", "verification_scope", "verification_method"],
        "official_decision": ["authority", "authority_level"],
    }

def create_ai_assertion(
    model_id: str,
    entity_ids: list,
    statement: str,
    source_refs: list,
    **kwargs
) -> dict:
    """Function used when AI generates assertions"""
    
    assertion = {
        "id": generate_id(),
        "entity_ids": entity_ids,
        "statement": statement,
        "source_refs": source_refs,
        
        # System enforced (cannot change)
        "recorded_at": OntologyAssertionDefaults.SYSTEM_ENFORCED["recorded_at"](),
        "schema_version": OntologyAssertionDefaults.SYSTEM_ENFORCED["schema_version"],
        
        # AI defaults
        "information_type": kwargs.get("information_type", "hypothesis"),
        "verification_status": "unverified",  # AI can only set unverified
        "author_or_model": model_id,
    }
    
    # Reject AI attempt to set verified
    if kwargs.get("verification_status") == "verified":
        raise ValueError("AI cannot set verification_status to 'verified'. Human review required.")
    
    # Reject AI attempt to set official_decision
    if kwargs.get("information_type") == "official_decision":
        raise ValueError("AI cannot create official_decision. Authority required.")
    
    return assertion
```

### Analytics Script Metadata Template

```python
# analytics_scripts/inventory_analysis.py
from ontology_sdk import OntologyClient, AssertionBuilder

def analyze_inventory_risk(product_id: str):
    client = OntologyClient()
    
    # Query source data (auto-capture source_refs)
    with client.track_sources() as tracker:
        inventory = client.get_entity(product_id)
        recent_events = client.query_events(
            entity_id=product_id,
            since="2026-01-01"
        )
    
    # Analysis result (created as hypothesis)
    risk_assessment = calculate_risk(inventory, recent_events)
    
    # Create assertion (system defaults auto-applied)
    assertion = AssertionBuilder() \
        .entity_ids([product_id]) \
        .statement(f"Inventory risk level: {risk_assessment['level']}") \
        .information_type("hypothesis") \
        .source_refs(tracker.captured_refs) \
        .build()  # Auto: recorded_at, schema_version, verification_status=unverified
    
    return assertion
```

## Human Responsibility Checkpoints

### Verified Promotion Workflow

```mermaid
graph LR
    A[AI-generated<br>hypothesis/unverified] -->|Analyst review| B[in_review]
    B -->|Evidence check| C{Sufficient evidence?}
    C -->|Yes| D[verified<br>+ evidence]
    C -->|No| E[Keep unverified<br>or disputed]
```

### Promotion Checklist

| Promotion | Required Checks | Responsible |
|---|---|---|
| `unverified` → `in_review` | Record review start | Analyst |
| `in_review` → `verified` | Evidence refs, verification scope/method | Analyst + Approver |
| `hypothesis` → `reviewed_assessment` | Explicit criteria review | Domain Expert |
| `reviewed_assessment` → `official_decision` | Authority adoption, validity period | Business Authority |

### Promotion SQL Example

```sql
-- Human-only verified promotion
UPDATE assertion
SET 
    verification_status = 'verified',
    verification_evidence = jsonb_build_object(
        'evidence_refs', ARRAY['source_record/LOG-001', 'source_record/LOG-002'],
        'checked_by', 'analyst_01',
        'checked_at', NOW()::text
    ),
    verification_scope = 'Sensor log timestamps comparison',
    verification_method = 'Direct source record inspection'
WHERE id = 'assert-001'
  AND verification_status IN ('unverified', 'in_review')
  -- Audit log records changer (handled by trigger)
;
```

## Pipeline Metadata Standards

### source_refs Auto-Fill Format

```json
{
  "source_refs": [
    {
      "source_id": "erp.inventory_transactions",
      "locator": "postgres://erp-prod/public/inventory_transactions?pk=txn_id&value=TXN-001",
      "source_version": "2026-01-10T09:55:00Z",
      "accessed_at": "2026-01-10T10:00:00Z",
      "availability": "available",
      
      "lineage": {
        "pipeline_run_id": "dbt-run-20260110-001",
        "job_name": "stg_inventory_events",
        "upstream_refs": [
          "erp.raw_inventory_log",
          "erp.product_master"
        ]
      }
    }
  ]
}
```

### Metadata Quality Checks

```sql
-- Auto-capture completeness check
SELECT 
    COUNT(*) FILTER (WHERE recorded_at IS NULL) as missing_recorded_at,
    COUNT(*) FILTER (WHERE source_refs = '[]'::jsonb) as missing_source_refs,
    COUNT(*) FILTER (WHERE author_or_model IS NULL) as missing_author,
    COUNT(*) FILTER (WHERE information_type IS NULL) as missing_type,
    COUNT(*) FILTER (WHERE verification_status IS NULL) as missing_status,
    COUNT(*) FILTER (
        WHERE verification_status = 'verified' 
        AND verification_evidence IS NULL
    ) as verified_without_evidence
FROM assertion
WHERE recorded_at > NOW() - INTERVAL '24 hours';
```

## Related Documentation

- [Data Governance](data-governance.md): Separate change paths
- [Implementation Guide](implementation-guide.md): Existing system integration
- [PostgreSQL Reference Implementation](../examples/manufacturing-postgres/README.en.md): DDL and CHECK constraints
