# 보안/ACL 및 4단계 액션 실행 계약

[English](security-acl-action-contract.en.md)

L1 원천 데이터 보호와 L2 공유 엔티티의 안전한 노출을 위한 접근 제어, 그리고 외부 서비스 API를 통한 액션 실행의 표준 계약입니다.

## 접근 제어 계층

```
┌─────────────────────────────────────────────────────────────────┐
│                        L3 활용 계층                              │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐        │
│  │  BI 도구  │  │ AI 에이전트│  │   API    │  │  대시보드  │        │
│  └────┬─────┘  └────┬─────┘  └────┬─────┘  └────┬─────┘        │
└───────┼─────────────┼─────────────┼─────────────┼──────────────┘
        │             │             │             │
        ▼             ▼             ▼             ▼
┌─────────────────────────────────────────────────────────────────┐
│                   역할 기반 접근 제어 (RBAC)                      │
│  ┌─────────────────────────────────────────────────────────┐    │
│  │  Row-Level Security (RLS) + Column Masking             │    │
│  └─────────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────────┘
        │                                         │
        ▼                                         ▼
┌───────────────────────┐         ┌───────────────────────────────┐
│   L2 공유 엔티티       │         │      L1 원천 데이터            │
│   (안전한 노출)        │         │      (제한된 접근)             │
│   - entity            │         │   - source_record             │
│   - entity_link       │         │   - 민감 payload              │
│   - assertion         │         │   - PII 컬럼                  │
└───────────────────────┘         └───────────────────────────────┘
```

## PostgreSQL Row-Level Security (RLS) 정책

### 역할 계층

```sql
-- 역할 생성
CREATE ROLE ontology_admin;        -- 모든 접근 권한
CREATE ROLE ontology_reader;       -- L2 읽기 + 제한된 L1
CREATE ROLE ontology_writer;       -- L2 쓰기 + 제한된 L1
CREATE ROLE production_dept;       -- 생산팀 전용
CREATE ROLE maintenance_dept;      -- 정비팀 전용
CREATE ROLE ai_agent;              -- AI 에이전트 (제한된 쓰기)
```

### L1 원천 데이터 보호

```sql
-- source_record 테이블에 RLS 활성화
ALTER TABLE source_record ENABLE ROW LEVEL SECURITY;

-- 관리자: 모든 접근
CREATE POLICY admin_all_source ON source_record
    TO ontology_admin
    USING (true);

-- 일반 독자: 민감하지 않은 원천만
CREATE POLICY reader_source_limited ON source_record
    FOR SELECT
    TO ontology_reader
    USING (source_system NOT IN ('confidential', 'pii', 'financial'));

-- 부서별: 자기 부서 원천만
CREATE POLICY dept_own_source ON source_record
    FOR SELECT
    TO production_dept, maintenance_dept
    USING (
        source_system = CASE
            WHEN pg_has_role(CURRENT_USER, 'production_dept', 'member') THEN 'production'
            WHEN pg_has_role(CURRENT_USER, 'maintenance_dept', 'member') THEN 'maintenance'
            ELSE NULL
        END
    );
```

### L2 공유 엔티티 노출

```sql
-- entity 테이블은 모든 reader에게 노출
ALTER TABLE entity ENABLE ROW LEVEL SECURITY;

CREATE POLICY reader_entity ON entity
    FOR SELECT
    TO ontology_reader, production_dept, maintenance_dept, ai_agent
    USING (true);

-- assertion: 읽기는 모두 가능, 쓰기는 역할별 제한
ALTER TABLE assertion ENABLE ROW LEVEL SECURITY;

CREATE POLICY reader_assertion ON assertion
    FOR SELECT
    TO ontology_reader, production_dept, maintenance_dept, ai_agent
    USING (true);

-- AI는 hypothesis/observation만 생성 가능
CREATE POLICY ai_write_assertion ON assertion
    FOR INSERT
    TO ai_agent
    WITH CHECK (
        information_type IN ('hypothesis', 'observation')
        AND verification_status = 'unverified'
    );

-- AI는 official_decision 생성 불가
CREATE POLICY no_ai_decision ON assertion
    FOR INSERT
    TO ai_agent
    WITH CHECK (information_type != 'official_decision');
```

### interpretation 부서 격리

```sql
ALTER TABLE interpretation ENABLE ROW LEVEL SECURITY;

-- 각 부서는 자신의 해석만 쓰기 가능
CREATE POLICY production_own_interpretation ON interpretation
    FOR ALL
    TO production_dept
    USING (author_department = 'production')
    WITH CHECK (author_department = 'production');

CREATE POLICY maintenance_own_interpretation ON interpretation
    FOR ALL
    TO maintenance_dept
    USING (author_department = 'maintenance')
    WITH CHECK (author_department = 'maintenance');

-- 모든 해석 읽기는 허용
CREATE POLICY read_all_interpretation ON interpretation
    FOR SELECT
    TO ontology_reader, production_dept, maintenance_dept, ai_agent
    USING (true);
```

## 파생 주장의 원천-ACL 상속 정책

`source_record`는 원천 시스템 기준으로 접근이 제한되지만, `assertion`은 모든 reader에게 노출된다. 이로 인해 assertion이 제한된 원천 내용을 인용하거나 복사하면 사이드 채널 유출이 발생할 수 있다.

### 두 가지 정책 옵션

| 정책 | 설명 | 적합한 경우 |
|------|------|------------|
| **엄격 전파 (Helix-style)** | 파생 assertion이 참조한 `source_refs` 중 가장 엄격한 ACL을 상속 | 원천 접근 없는 사용자가 파생 사실도 볼 수 없어야 할 때 |
| **정의 공개 / 링크 마스킹 (Unity-style)** | L2 `concept_definition` 메타데이터는 공개, 제한된 원천 링크/레코드는 숨김 | 정의와 구조는 공유하되 세부 원천은 보호할 때 |

### 엄격 전파 (Strict Propagation)

파생 assertion이 참조한 source_record 중 가장 제한적인 ACL을 상속한다.

```sql
CREATE OR REPLACE FUNCTION get_strictest_source_acl(p_source_refs JSONB)
RETURNS TEXT[] AS $$
DECLARE
    v_acls TEXT[] := ARRAY[]::TEXT[];
    v_ref JSONB;
    v_source_system TEXT;
BEGIN
    FOR v_ref IN SELECT * FROM jsonb_array_elements(p_source_refs)
    LOOP
        SELECT source_system INTO v_source_system
        FROM source_record
        WHERE id::text = (v_ref->>'source_id')
           OR source_id = (v_ref->>'source_id');

        IF v_source_system IN ('confidential', 'pii', 'financial') THEN
            v_acls := array_append(v_acls, v_source_system);
        END IF;
    END LOOP;

    RETURN v_acls;
END;
$$ LANGUAGE plpgsql STABLE;

-- 엄격 전파 RLS 정책
CREATE POLICY strict_propagation_assertion ON assertion
    FOR SELECT
    TO ontology_reader
    USING (
        NOT EXISTS (
            SELECT 1 FROM unnest(get_strictest_source_acl(source_refs)) AS restricted_system
            WHERE restricted_system IN ('confidential', 'pii', 'financial')
        )
        OR pg_has_role(CURRENT_USER, 'ontology_admin', 'member')
    );
```

### 정의 공개 / 링크 마스킹 (Definition-Visible / Link-Masked)

L2 `concept_definition` 메타데이터는 모든 reader에게 공개하되, 제한된 원천 링크는 마스킹한다.

```sql
CREATE OR REPLACE VIEW assertion_with_masked_refs AS
SELECT
    a.id,
    a.entity_ids,
    a.statement,
    a.information_type,
    a.verification_status,
    a.author_or_model,
    a.semantic_context,
    a.occurred_at,
    a.recorded_at,
    -- 제한된 원천 링크 마스킹
    CASE
        WHEN EXISTS (
            SELECT 1 FROM jsonb_array_elements(a.source_refs) AS ref
            JOIN source_record sr ON sr.source_id = ref->>'source_id'
            WHERE sr.source_system IN ('confidential', 'pii', 'financial')
        )
        THEN jsonb_build_array(jsonb_build_object(
            'source_id', 'RESTRICTED',
            'availability', 'access_required',
            'masked_count', jsonb_array_length(a.source_refs)
        ))
        ELSE a.source_refs
    END AS source_refs
FROM assertion a;

GRANT SELECT ON assertion_with_masked_refs TO ontology_reader;
```

### 정책 선택 기준

| 기준 | 엄격 전파 선택 | 정의 공개 선택 |
|------|---------------|---------------|
| 규제 요구사항 | 개인정보, 금융정보 완전 격리 필요 | 메타데이터 공유 허용 |
| 협업 필요성 | 부서 간 데이터 격리 우선 | 정의 표준화 협업 우선 |
| 감사 추적 | 파생물까지 추적 필수 | 원천만 추적하면 충분 |

## 민감 컬럼 마스킹

### 마스킹 뷰 생성

```sql
-- source_record의 민감 필드 마스킹
CREATE OR REPLACE VIEW source_record_masked AS
SELECT
    id,
    source_system,
    source_id,
    record_type,

    -- PII가 포함된 payload 마스킹
    CASE
        WHEN source_system IN ('pii', 'hr') THEN '{"masked": true}'::jsonb
        ELSE payload - 'personal_data' - 'contact_info' - 'ssn' - 'salary'
    END AS payload,

    occurred_at,
    recorded_at,
    collector,
    collection_method,
    completeness,

    -- 세부 이슈 대신 존재 여부만
    CASE
        WHEN known_issues IS NOT NULL THEN ARRAY['issues_present']
        ELSE NULL
    END AS known_issues_indicator

FROM source_record;

-- 역할에 따른 뷰 접근 부여
GRANT SELECT ON source_record_masked TO ontology_reader;
REVOKE SELECT ON source_record FROM ontology_reader;
```

### execution_event 마스킹

```sql
CREATE OR REPLACE VIEW execution_event_masked AS
SELECT
    id,
    entity_ids,
    action_type,
    action_description,
    target_system,

    -- 상세 payload 대신 존재 여부만
    CASE WHEN request_payload IS NOT NULL
         THEN '{"present": true}'::jsonb
         ELSE NULL
    END AS request_summary,
    CASE WHEN response_payload IS NOT NULL
         THEN '{"present": true}'::jsonb
         ELSE NULL
    END AS response_summary,

    -- idempotency_key는 보안상 숨김
    NULL::varchar AS idempotency_key,

    execution_status,
    verification_status,
    requested_at,
    executed_at,
    completed_at,
    recorded_at,

    -- executor는 마스킹
    CASE
        WHEN executor LIKE '%@%' THEN 'user_***'
        ELSE LEFT(executor, 10) || '***'
    END AS executor_masked,

    decision_ref,
    is_compensation
FROM execution_event;
```

## 4단계 액션 실행 계약

외부 서비스 API를 통해 실제 업무 액션을 실행할 때의 표준 계약입니다.

### 개요

```
┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│  1. 사전검증 │───▶│  2. 권한확인 │───▶│  3. 실행    │───▶│  4. 감사기록 │
│  Dry-run    │    │  Auth/Policy│    │  Idempotent │    │  + 보상경로  │
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
```

### 1단계: Dry-run / 영향 미리보기

실제 변경 없이 영향 범위를 확인합니다.

```python
def execute_action_step1_dryrun(action: ActionRequest) -> DryRunResult:
    """사전 검증: 영향 범위와 예상 결과 확인"""

    # 대상 시스템에 dry-run 요청
    result = target_api.preview(
        action=action.action_type,
        payload=action.payload,
        dry_run=True
    )

    return DryRunResult(
        affected_entities=result.affected_entities,
        estimated_impact=result.impact_summary,
        reversible=result.is_reversible,
        required_permissions=result.required_permissions,
        conflicts=result.potential_conflicts,
        warnings=result.warnings
    )
```

```sql
-- execution_event에 dry-run 결과 기록
INSERT INTO execution_event (
    id, entity_ids, action_type, action_description,
    target_system, request_payload,
    execution_status, verification_status,
    requested_at, executor
) VALUES (
    'exec-dryrun-001',
    ARRAY['equipment-001'],
    'create_work_order',
    'Dry-run: Create inspection work order',
    'work_order_system',
    '{"dry_run": true, "equipment_id": "MACHINE-DEMO"}'::jsonb,
    'dry_run_complete',
    'unverified',
    NOW(),
    'automation_agent_v1'
);
```

### 2단계: 권한 및 정책 확인

실행 권한과 정책 준수를 확인합니다.

```python
def execute_action_step2_authorize(
    action: ActionRequest,
    dry_run_result: DryRunResult,
    executor: str
) -> AuthorizationResult:
    """권한 확인: 실행자의 권한과 정책 준수 검증"""

    # 1. 실행자 권한 확인
    permissions = get_user_permissions(executor)
    if not has_required_permissions(permissions, dry_run_result.required_permissions):
        return AuthorizationResult(
            authorized=False,
            reason="Insufficient permissions",
            missing=set(dry_run_result.required_permissions) - set(permissions)
        )

    # 2. 관련 결정 확인 (필요 시)
    if action.requires_decision:
        decision = get_effective_decision(
            entity_id=action.target_entity,
            decision_type=action.decision_type
        )
        if not decision or decision.superseded_by:
            return AuthorizationResult(
                authorized=False,
                reason="No valid decision found"
            )

    # 3. 정책 위반 검사
    policy_check = check_policies(action, dry_run_result)
    if not policy_check.passed:
        return AuthorizationResult(
            authorized=False,
            reason=f"Policy violation: {policy_check.violations}"
        )

    return AuthorizationResult(
        authorized=True,
        decision_ref=decision.id if decision else None,
        policy_ref=policy_check.policy_id
    )
```

### 3단계: 멱등성 키 실행

중복 실행을 방지하면서 액션을 실행합니다.

```python
def execute_action_step3_execute(
    action: ActionRequest,
    authorization: AuthorizationResult,
    idempotency_key: str
) -> ExecutionResult:
    """실행: 멱등성 키로 중복 방지하면서 실행"""

    # 멱등성 키 중복 확인
    existing = get_execution_by_idempotency_key(idempotency_key)
    if existing:
        if existing.execution_status == 'success':
            return ExecutionResult(
                status='already_completed',
                original_execution=existing
            )
        elif existing.execution_status == 'pending':
            return ExecutionResult(
                status='in_progress',
                original_execution=existing
            )

    # 실행 기록 생성
    execution_id = create_execution_event(
        action=action,
        authorization=authorization,
        idempotency_key=idempotency_key,
        status='pending'
    )

    try:
        # 실제 API 호출
        response = target_api.execute(
            action=action.action_type,
            payload=action.payload,
            idempotency_key=idempotency_key
        )

        # 성공 기록
        update_execution_event(
            execution_id=execution_id,
            status='success',
            response=response,
            executed_at=datetime.utcnow()
        )

        return ExecutionResult(status='success', response=response)

    except TimeoutError:
        # 타임아웃: 상태 불확실
        update_execution_event(
            execution_id=execution_id,
            status='timeout',
            notes='Execution timed out, actual status unknown'
        )
        return ExecutionResult(status='timeout', execution_id=execution_id)

    except Exception as e:
        # 실패 기록
        update_execution_event(
            execution_id=execution_id,
            status='failed',
            error=str(e)
        )
        return ExecutionResult(status='failed', error=str(e))
```

### 4단계: 감사 로깅 및 보상/롤백 경로

실행 결과를 기록하고 복구 경로를 준비합니다.

```python
def execute_action_step4_audit(
    execution: ExecutionResult,
    action: ActionRequest
) -> AuditRecord:
    """감사 기록 및 보상 경로 준비"""

    # 감사 로그 기록
    audit_record = {
        "execution_id": execution.execution_id,
        "action_type": action.action_type,
        "target_system": action.target_system,
        "executor": action.executor,
        "status": execution.status,
        "timestamp": datetime.utcnow().isoformat(),
        "entity_ids": action.entity_ids,
    }

    # 보상 경로 계획
    if execution.status == 'success':
        compensation = plan_compensation(action, execution.response)
        audit_record["compensation_available"] = compensation is not None
        audit_record["compensation_action"] = compensation

    # DB에 감사 기록
    log_audit(audit_record)

    # 성공적인 실행에 대한 assertion 생성
    if execution.status == 'success':
        create_assertion(
            entity_ids=action.entity_ids,
            statement=f"Action {action.action_type} executed successfully",
            information_type='execution_result',
            verification_status='verified',
            verification_evidence={
                "evidence_refs": [f"execution_event/{execution.execution_id}"],
                "checked_by": "system",
                "checked_at": datetime.utcnow().isoformat()
            },
            source_refs=[{
                "source_id": execution.execution_id,
                "locator": f"execution_event/{execution.execution_id}",
                "availability": "available"
            }]
        )

    return audit_record
```

### 보상 액션 실행

```sql
-- 보상 액션 기록
INSERT INTO execution_event (
    id, entity_ids, action_type, action_description,
    target_system, request_payload,
    execution_status, verification_status,
    requested_at, executor,
    compensation_action,  -- 원본 실행 참조
    is_compensation       -- 보상 액션 플래그
) VALUES (
    'exec-compensation-001',
    ARRAY['inventory-001'],
    'reverse_adjustment',
    'Compensation: Reverse inventory adjustment',
    'erp',
    '{"original_adjustment": -50, "reversal": 50}'::jsonb,
    'pending',
    'unverified',
    NOW(),
    'admin_01',
    'exec-002',  -- 원본 실행
    TRUE
);
```

## 타임아웃 처리 프로토콜

```python
def handle_timeout_execution(execution_id: str):
    """타임아웃된 실행의 상태 확인 및 처리"""

    execution = get_execution_event(execution_id)

    # 1. 대상 시스템에서 실제 상태 조회
    actual_status = target_api.get_status(
        idempotency_key=execution.idempotency_key
    )

    if actual_status.completed:
        # 실제로 성공했음
        update_execution_event(
            execution_id=execution_id,
            status='success',
            response=actual_status.result,
            notes='Recovered from timeout, action was successful'
        )
    elif actual_status.in_progress:
        # 아직 처리 중
        # 재시도 금지, 완료 대기
        pass
    else:
        # 실패 확인
        update_execution_event(
            execution_id=execution_id,
            status='failed',
            notes='Recovered from timeout, action failed'
        )
```

## 참조 문서

- [데이터 거버넌스](data-governance.md): 변경 경로 분리
- [결정 수렴 플레이북](decision-convergence-playbook.md): 결정 채택 절차
- [PostgreSQL 레퍼런스 구현](../examples/manufacturing-postgres/README.md): RLS 정책 DDL
