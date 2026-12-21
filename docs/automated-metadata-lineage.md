# 자동 메타데이터 및 계보 캡처 패턴

[English](automated-metadata-lineage.en.md)

수동 메타데이터 입력 피로를 줄이기 위해 시스템이 자동으로 캡처하는 항목과 사람이 개입해야 하는 항목을 명확히 구분합니다.

## 자동 vs 수동 경계

| 항목 | 자동 캡처 | 사람 개입 | 비고 |
|---|---|---|---|
| `source_refs` | CDC/ETL 파이프라인 | 수동 입력 원천 | 시스템 연동된 원천만 자동 |
| `recorded_at` | 시스템 타임스탬프 | 불필요 | 항상 자동 |
| `occurred_at` | 원천 시스템 제공 시 | 미제공 시 NULL | 추정 금지 |
| `pipeline_run_id` | 파이프라인 실행 ID | 불필요 | CDC/ETL 자동 |
| `schema_version` | 마이그레이션 도구 | 불필요 | 자동 추적 |
| `author_or_model` | AI/시스템 ID | 사람 작성 시 | 시스템 기본값 |
| `information_type` | 시스템 기본값 | 승격/변경 시 | 자동 승격 금지 |
| `verification_status` | 기본 `unverified` | `verified`/`disputed` | 사람만 승격 |
| `verification_evidence` | 불필요 | `verified` 필수 | 사람 책임 |

## CDC/ETL 자동 캡처 패턴

### Debezium (CDC) 연동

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

### dbt 모델 계보 캡처

```yaml
# dbt_project.yml
models:
  manufacturing:
    +meta:
      ontology:
        auto_capture:
          - source_refs  # 자동으로 upstream 모델 추적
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

### OpenLineage 메타데이터 수집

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

## AI 에이전트 기본값 패턴

### AI 생성 주장의 시스템 강제 기본값

```python
class OntologyAssertionDefaults:
    """AI 에이전트가 주장을 생성할 때 적용되는 기본값"""
    
    SYSTEM_ENFORCED = {
        # 항상 자동 설정 (AI가 변경 불가)
        "recorded_at": lambda: datetime.utcnow().isoformat(),
        "schema_version": "1.0",
    }
    
    AI_DEFAULTS = {
        # AI 생성 시 기본값 (사람이 승격 가능)
        "information_type": "hypothesis",  # AI 추론은 기본 가설
        "verification_status": "unverified",
        "author_or_model": None,  # 호출 시 모델 ID로 채움
    }
    
    HUMAN_ONLY = {
        # 사람만 설정 가능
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
    """AI가 주장을 생성할 때 사용하는 함수"""
    
    assertion = {
        "id": generate_id(),
        "entity_ids": entity_ids,
        "statement": statement,
        "source_refs": source_refs,
        
        # 시스템 강제 (변경 불가)
        "recorded_at": OntologyAssertionDefaults.SYSTEM_ENFORCED["recorded_at"](),
        "schema_version": OntologyAssertionDefaults.SYSTEM_ENFORCED["schema_version"],
        
        # AI 기본값
        "information_type": kwargs.get("information_type", "hypothesis"),
        "verification_status": "unverified",  # AI는 unverified만 가능
        "author_or_model": model_id,
    }
    
    # AI가 verified로 설정 시도 시 거부
    if kwargs.get("verification_status") == "verified":
        raise ValueError("AI cannot set verification_status to 'verified'. Human review required.")
    
    # AI가 official_decision 설정 시도 시 거부
    if kwargs.get("information_type") == "official_decision":
        raise ValueError("AI cannot create official_decision. Authority required.")
    
    return assertion
```

### 분석 스크립트 메타데이터 템플릿

```python
# analytics_scripts/inventory_analysis.py
from ontology_sdk import OntologyClient, AssertionBuilder

def analyze_inventory_risk(product_id: str):
    client = OntologyClient()
    
    # 원천 데이터 조회 (자동으로 source_refs 캡처)
    with client.track_sources() as tracker:
        inventory = client.get_entity(product_id)
        recent_events = client.query_events(
            entity_id=product_id,
            since="2026-01-01"
        )
    
    # 분석 결과 (가설로 생성)
    risk_assessment = calculate_risk(inventory, recent_events)
    
    # 주장 생성 (시스템 기본값 자동 적용)
    assertion = AssertionBuilder() \
        .entity_ids([product_id]) \
        .statement(f"Inventory risk level: {risk_assessment['level']}") \
        .information_type("hypothesis") \
        .source_refs(tracker.captured_refs) \
        .build()  # 자동: recorded_at, schema_version, verification_status=unverified
    
    return assertion
```

## 사람 책임 체크포인트

### verified 승격 워크플로

```mermaid
graph LR
    A[AI 생성<br>hypothesis/unverified] -->|분석가 검토| B[in_review]
    B -->|증거 확인| C{충분한 증거?}
    C -->|예| D[verified<br>+ evidence]
    C -->|아니오| E[unverified 유지<br>또는 disputed]
```

### 승격 체크리스트

| 승격 대상 | 필수 확인 | 담당자 |
|---|---|---|
| `unverified` → `in_review` | 검토 시작 기록 | 분석가 |
| `in_review` → `verified` | 증거 참조, 검증 범위/방법 | 분석가 + 승인자 |
| `hypothesis` → `reviewed_assessment` | 명시적 기준 대비 검토 | 도메인 전문가 |
| `reviewed_assessment` → `official_decision` | 권한자 채택, 유효 기간 | 업무 권한자 |

### 승격 SQL 예시

```sql
-- 사람만 실행 가능한 verified 승격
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
  -- 감사 로그에 변경자 기록 (트리거가 처리)
;
```

## 파이프라인 메타데이터 표준

### source_refs 자동 채움 형식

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

### 메타데이터 품질 검사

```sql
-- 자동 캡처 완전성 검사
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

## 참조 문서

- [데이터 거버넌스](data-governance.md): 변경 경로 분리
- [구현 가이드](implementation-guide.md): 기존 시스템 연동
- [PostgreSQL 레퍼런스 구현](../examples/manufacturing-postgres/README.md): DDL 및 CHECK 제약
