# 결정 수렴 플레이북

[English](decision-convergence-playbook.en.md)

독립적인 팀/AI 해석(`interpretation`)이 공식 운영 결정(`official_decision`)으로 수렴하는 절차입니다. L1/L2 공유 사실을 덮어쓰지 않고 해석의 독립성을 보존합니다.

## 핵심 원칙

1. **해석은 사실이 아니다**: 각 부서/AI의 해석은 목적, 기준, 맥락이 다르다. 평균내거나 한 해석을 공통 사실로 승격하지 않는다.
2. **결정은 해석의 소유권 이전이 아니다**: 공식 결정은 해석을 "채택"하는 것이지 해석을 삭제하거나 덮어쓰는 것이 아니다.
3. **결정의 존재 ≠ 내용의 타당성**: 위원회 결정이 있다고 그 내용이 기술적으로 옳다는 증명이 아니다.
4. **결정의 존재 ≠ 실행 권한**: 결정 기록과 실행 권한은 별개다.
5. **정의의 인증 ≠ 주장의 검증**: `concept_definition`의 `certified`/`published` 상태는 개별 `assertion`의 `verified` 상태와 독립적이다. 정의를 인증해도 그 정의를 사용하는 모든 주장이 자동으로 검증되지 않는다.

## 수렴 워크플로

```
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│   해석 등록      │───▶│   수렴 제안      │───▶│   결정 채택      │
│  (independent)  │    │   (proposed)    │    │   (accepted)    │
└─────────────────┘    └─────────────────┘    └─────────────────┘
        │                      │                      │
        │                      ▼                      ▼
        │              ┌───────────────┐      ┌───────────────┐
        └──────────────│   거절/보류    │      │   공식 결정    │
                       │  (rejected)   │      │ decision_event │
                       └───────────────┘      └───────────────┘
```

### 1단계: 해석 등록 (Independent)

각 부서/AI는 독립적으로 해석을 등록합니다.

```json
{
  "id": "interp-prod-001",
  "entity_ids": ["equipment-001"],
  "statement": "40분 정지로 납기 위험 높음",
  "purpose": "delivery_risk",
  "criteria": "당일 출고 약속 대비 생산 차질",
  "author_department": "production",
  "information_type": "reviewed_assessment",
  "verification_status": "unverified",
  "convergence_status": "independent"
}
```

### 2단계: 수렴 제안 (Proposed)

Domain Steward 또는 권한자가 해석을 공식 결정 후보로 제안합니다.

```sql
UPDATE interpretation
SET convergence_status = 'proposed',
    -- 제안자와 제안 시각 기록
    attributes = attributes || '{"proposed_by": "domain_steward_01", "proposed_at": "2026-01-10T14:00:00Z"}'
WHERE id = 'interp-prod-001';
```

### 3단계: 충돌 검토

동일 엔티티에 대한 다른 해석과 비교합니다.

| 해석 | 부서 | 목적 | 결론 | 기준 |
|---|---|---|---|---|
| interp-prod-001 | 생산 | delivery_risk | 위험 높음 | 당일 출고 |
| interp-maint-001 | 정비 | recurrence_risk | 판단 불가 | 30일 이력 필요 |

**충돌 해결 규칙:**
- 목적이 다르면 충돌이 아님: 각각 독립 평가로 보존
- 같은 목적인데 결론이 다르면: 기준/근거 비교 → Domain Steward 조정

### 4단계: 결정 채택 (Accepted)

권한자가 해석을 공식 결정으로 채택합니다.

```sql
-- 1. 결정 생성
INSERT INTO decision_event (
    id, entity_ids, decision_type, decision_statement,
    rationale, authority, authority_level,
    effective_from, decided_at, ttl_days, auto_expire
) VALUES (
    'decision-delivery-001',
    ARRAY['order-001', 'equipment-001'],
    'risk_assessment',
    '40분 정지로 ORD-2026-0110-001 납기 위험 높음으로 판단',
    'Production team assessment based on same-day commitment',
    'Operations Committee',
    'committee',
    NOW(), NOW(), 7, TRUE  -- 7일 후 자동 만료, 재검토 필요
);

-- 2. 해석 상태 업데이트
UPDATE interpretation
SET convergence_status = 'accepted',
    converged_to_decision = 'decision-delivery-001'
WHERE id = 'interp-prod-001';
```

## 워크플로별 기본 참조 계약

| 워크플로 | 소비 대상 | 금지 대상 |
|---|---|---|
| 자동 재주문 | `official_decision` (verified/in_review) | 원시 `interpretation` |
| 설비 재가동 | `official_decision` + `execution_event` 확인 | Wiki 요약만으로 판단 |
| 재고 조정 | `execution_result` (verified) | 미검증 `hypothesis` |
| 위험 보고서 | `official_decision` 또는 명시된 `interpretation` (출처 표시) | 혼합된 미구분 평가 |

**예시: 자동 재주문 시스템**

```sql
-- 올바른 참조: 유효한 공식 결정만 조회
SELECT d.decision_statement, d.authority
FROM decision_event d
WHERE 'product-001' = ANY(d.entity_ids)
  AND d.decision_type = 'reorder_trigger'
  AND d.superseded_by IS NULL
  AND (d.effective_to IS NULL OR d.effective_to > NOW())
  AND d.verification_status IN ('verified', 'in_review');

-- 금지: 원시 interpretation을 직접 소비
-- SELECT * FROM interpretation WHERE purpose = 'stock_level'; -- 금지
```

## 충돌 에스컬레이션 RACI

| 역할 | R(책임) | A(승인) | C(협의) | I(통보) |
|---|---|---|---|---|
| **Domain Steward** | 충돌 식별, 기준 비교, 조정안 작성 | | | |
| **Data Owner** | | 정의 변경 승인 | 영향 범위 | |
| **업무 권한자** | | 공식 결정 채택 | | |
| **관련 부서** | | | 해석 근거 제공 | 결정 결과 |
| **AI/시스템** | | | | 자동 처리 대기 |

### 에스컬레이션 임계값

| 조건 | 임계값 | 에스컬레이션 대상 |
|---|---|---|
| 같은 목적의 해석 충돌 | 2개 이상 | Domain Steward |
| 해석 대기 시간 | 24시간 | Domain Steward → 업무 권한자 |
| 결정 대기 시간 | 48시간 | 업무 권한자 → 상위 위원회 |
| 고위험 결정 | `risk_level = 'high'` | 즉시 위원회 |

### SLA 및 해결 기준

| 우선순위 | 첫 응답 | 해결 목표 | 해결 기준 |
|---|---|---|---|
| 긴급 (생산 중단) | 1시간 | 4시간 | 결정 채택 또는 임시 조치 |
| 높음 (납기 위험) | 4시간 | 24시간 | 결정 채택 |
| 보통 | 24시간 | 72시간 | 결정 채택 또는 보류 사유 |
| 낮음 | 72시간 | 1주일 | 결정 또는 종결 |

## TTL/만료 및 자동 재검토

### 결정 TTL 설정

```sql
-- 7일 후 자동 만료되는 결정
INSERT INTO decision_event (
    id, decision_type, decision_statement,
    ttl_days, auto_expire, effective_from
) VALUES (
    'decision-temp-001', 'temporary_measure',
    'Temporary production adjustment',
    7, TRUE, NOW()
);
```

### 자동 재검토 트리거

| 트리거 | 조건 | 재검토 기한 |
|---|---|---|
| TTL 만료 | `effective_from + ttl_days < NOW()` | 만료 7일 전 |
| L1 원천 정정 | 참조된 source_record 변경 | 24시간 |
| L2 정의 변경 | `concept_definition` 버전 변경 | 48시간 |
| 상위 결정 변경 | supersedes 체인의 결정 변경 | 24시간 |

### L2 정의 변경 시 논리적 영향 점검

공통 정의 변경 전 아래 3단계를 수행한다:

1. **영향 대상 식별**: 변경된 정의를 참조하는 기존 주장·결정·보고서 중 분류나 계산 결과가 달라지는 항목을 식별한다.
2. **논리적 충돌 확인**: 새 규칙과 기존 규칙·정의 간 논리적 모순이 없는지 확인한다.
3. **재검토 대기열 등록**: 변경된 정의에 의존하는 공식 결정을 `re_review_queue`에 등록한다.

```sql
-- 정의 변경 시 의존 결정 재검토 큐잉 (예: 가용 재고 정의 v1→v2)
INSERT INTO re_review_queue (target_table, target_id, trigger_type, trigger_ref, due_at)
SELECT 'decision_event', d.id, 'definition_change', 'concept_definition/available_inventory/v2', NOW() + INTERVAL '48 hours'
FROM decision_event d
JOIN assertion a ON a.id = ANY(
    SELECT unnest(string_to_array(d.supporting_refs::text, ','))
)
WHERE a.semantic_context->>'definition_id' = 'available_inventory'
  AND d.superseded_by IS NULL;
```

**주의**: 정의 변경은 예상치 못한 연쇄 효과를 일으킬 수 있다. 예를 들어 "도서관 이용 자격 = 재학생"을 "재학생 또는 졸업생"으로 확대하면, "도서관 이용자 = 학생 할인 대상"이라는 별도 규칙에 의해 졸업생에게도 학생 할인이 적용되는 오류가 발생할 수 있다. 변경된 정의가 참조하는 모든 하위 규칙과의 충돌을 반드시 점검한다.

**제조업 예시**: "가용 재고" 정의가 "실물 재고 - 예약"에서 "실물 재고 - 예약 - 품질검사대기"로 변경되면, 기존 "가용 재고 500개" 기준 발주 결정이 "가용 재고 450개"로 재계산되어 발주 조건이 충족될 수 있다. 상세 예제는 [PostgreSQL 레퍼런스 구현](../examples/manufacturing-postgres/README.md)의 `concept_definition` 테이블과 "정의 변경 영향 점검" 쿼리를 참조한다.

### 재검토 큐 처리

```sql
-- 대기 중인 재검토 조회
SELECT * FROM pending_re_reviews
WHERE urgency IN ('overdue', 'urgent')
ORDER BY due_at;

-- 재검토 완료 처리
UPDATE re_review_queue
SET completed_at = NOW(),
    resolution = 'renewed',  -- 또는 'expired', 'corrected', 'dismissed'
    notes = 'Reviewed by domain steward, decision renewed for 7 days'
WHERE id = 123;
```

## 감사 추적

모든 수렴 과정은 `audit_log`에 기록됩니다:

- 해석 등록
- 수렴 상태 변경 (independent → proposed → accepted/rejected)
- 결정 생성/변경/대체
- 재검토 완료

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

## 참조 문서

- [데이터 거버넌스](data-governance.md): 변경 경로 분리
- [PostgreSQL 레퍼런스 구현](../examples/manufacturing-postgres/README.md): 실제 DDL 및 예제
- [보안/ACL 및 액션 계약](security-acl-action-contract.md): 실행 권한 분리
