# Security/ACL & 4-Step Action Execution Contract

[한국어](security-acl-action-contract.md)

Access control for protecting L1 source data while safely exposing L2 shared entities, and the standard contract for executing actions via external service APIs.

## Access Control Layers

```
┌─────────────────────────────────────────────────────────────────┐
│                        L3 Consumption Layer                     │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐        │
│  │ BI Tools │  │ AI Agents│  │   APIs   │  │Dashboards│        │
│  └────┬─────┘  └────┬─────┘  └────┬─────┘  └────┬─────┘        │
└───────┼─────────────┼─────────────┼─────────────┼──────────────┘
        │             │             │             │
        ▼             ▼             ▼             ▼
┌─────────────────────────────────────────────────────────────────┐
│                   Role-Based Access Control (RBAC)              │
│  ┌─────────────────────────────────────────────────────────┐    │
│  │  Row-Level Security (RLS) + Column Masking             │    │
│  └─────────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────────┘
        │                                         │
        ▼                                         ▼
┌───────────────────────┐         ┌───────────────────────────────┐
│   L2 Shared Entities  │         │      L1 Source Data           │
│   (Safe Exposure)     │         │      (Restricted Access)      │
│   - entity            │         │   - source_record             │
│   - entity_link       │         │   - Sensitive payloads        │
│   - assertion         │         │   - PII columns               │
└───────────────────────┘         └───────────────────────────────┘
```

## PostgreSQL Row-Level Security (RLS) Policies

### Role Hierarchy

```sql
-- Create roles
CREATE ROLE ontology_admin;        -- Full access
CREATE ROLE ontology_reader;       -- L2 read + limited L1
CREATE ROLE ontology_writer;       -- L2 write + limited L1
CREATE ROLE production_dept;       -- Production team only
CREATE ROLE maintenance_dept;      -- Maintenance team only
CREATE ROLE ai_agent;              -- AI agent (limited write)
```

### L1 Source Data Protection

```sql
-- Enable RLS on source_record table
ALTER TABLE source_record ENABLE ROW LEVEL SECURITY;

-- Admin: full access
CREATE POLICY admin_all_source ON source_record 
    TO ontology_admin 
    USING (true);

-- Reader: non-sensitive sources only
CREATE POLICY reader_source_limited ON source_record 
    FOR SELECT 
    TO ontology_reader
    USING (source_system NOT IN ('confidential', 'pii', 'financial'));

-- Department: own department sources only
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

### L2 Shared Entity Exposure

```sql
-- entity table is exposed to all readers
ALTER TABLE entity ENABLE ROW LEVEL SECURITY;

CREATE POLICY reader_entity ON entity 
    FOR SELECT 
    TO ontology_reader, production_dept, maintenance_dept, ai_agent
    USING (true);

-- assertion: read by all, write by role
ALTER TABLE assertion ENABLE ROW LEVEL SECURITY;

CREATE POLICY reader_assertion ON assertion 
    FOR SELECT 
    TO ontology_reader, production_dept, maintenance_dept, ai_agent
    USING (true);

-- AI can only create hypothesis/observation
CREATE POLICY ai_write_assertion ON assertion 
    FOR INSERT 
    TO ai_agent
    WITH CHECK (
        information_type IN ('hypothesis', 'observation')
        AND verification_status = 'unverified'
    );

-- AI cannot create official_decision
CREATE POLICY no_ai_decision ON assertion 
    FOR INSERT 
    TO ai_agent
    WITH CHECK (information_type != 'official_decision');
```

### interpretation Department Isolation

```sql
ALTER TABLE interpretation ENABLE ROW LEVEL SECURITY;

-- Each department can only write their own interpretations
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

-- All interpretations readable
CREATE POLICY read_all_interpretation ON interpretation 
    FOR SELECT 
    TO ontology_reader, production_dept, maintenance_dept, ai_agent
    USING (true);
```

## Sensitive Column Masking

### Masking Views

```sql
-- Mask sensitive fields in source_record
CREATE OR REPLACE VIEW source_record_masked AS
SELECT 
    id,
    source_system,
    source_id,
    record_type,
    
    -- Mask PII-containing payloads
    CASE 
        WHEN source_system IN ('pii', 'hr') THEN '{"masked": true}'::jsonb
        ELSE payload - 'personal_data' - 'contact_info' - 'ssn' - 'salary'
    END AS payload,
    
    occurred_at,
    recorded_at,
    collector,
    collection_method,
    completeness,
    
    -- Show presence only, not details
    CASE 
        WHEN known_issues IS NOT NULL THEN ARRAY['issues_present']
        ELSE NULL
    END AS known_issues_indicator
    
FROM source_record;

-- Grant view access by role
GRANT SELECT ON source_record_masked TO ontology_reader;
REVOKE SELECT ON source_record FROM ontology_reader;
```

### execution_event Masking

```sql
CREATE OR REPLACE VIEW execution_event_masked AS
SELECT
    id,
    entity_ids,
    action_type,
    action_description,
    target_system,
    
    -- Show presence only, not detail payloads
    CASE WHEN request_payload IS NOT NULL 
         THEN '{"present": true}'::jsonb 
         ELSE NULL 
    END AS request_summary,
    CASE WHEN response_payload IS NOT NULL 
         THEN '{"present": true}'::jsonb 
         ELSE NULL 
    END AS response_summary,
    
    -- Hide idempotency_key for security
    NULL::varchar AS idempotency_key,
    
    execution_status,
    verification_status,
    requested_at,
    executed_at,
    completed_at,
    recorded_at,
    
    -- Mask executor
    CASE 
        WHEN executor LIKE '%@%' THEN 'user_***'
        ELSE LEFT(executor, 10) || '***'
    END AS executor_masked,
    
    decision_ref,
    is_compensation
FROM execution_event;
```

## 4-Step Action Execution Contract

Standard contract for executing real business actions via external service APIs.

### Overview

```
┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│  1. Dry-run │───▶│  2. Authz   │───▶│  3. Execute │───▶│  4. Audit   │
│   Preview   │    │  Policy     │    │  Idempotent │    │  + Rollback │
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
```

### Step 1: Dry-run / Impact Preview

Verify impact scope without making actual changes.

```python
def execute_action_step1_dryrun(action: ActionRequest) -> DryRunResult:
    """Pre-validation: Check impact scope and expected results"""
    
    # Send dry-run request to target system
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
-- Record dry-run result in execution_event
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

### Step 2: Authorization & Policy Verification

Verify executor permissions and policy compliance.

```python
def execute_action_step2_authorize(
    action: ActionRequest, 
    dry_run_result: DryRunResult,
    executor: str
) -> AuthorizationResult:
    """Authorization: Verify executor permissions and policy compliance"""
    
    # 1. Check executor permissions
    permissions = get_user_permissions(executor)
    if not has_required_permissions(permissions, dry_run_result.required_permissions):
        return AuthorizationResult(
            authorized=False,
            reason="Insufficient permissions",
            missing=set(dry_run_result.required_permissions) - set(permissions)
        )
    
    # 2. Check related decisions (if required)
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
    
    # 3. Policy violation check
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

### Step 3: Idempotency-Key Execution

Execute action with duplicate prevention.

```python
def execute_action_step3_execute(
    action: ActionRequest,
    authorization: AuthorizationResult,
    idempotency_key: str
) -> ExecutionResult:
    """Execute: Execute with idempotency key to prevent duplicates"""
    
    # Check idempotency key duplicate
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
    
    # Create execution record
    execution_id = create_execution_event(
        action=action,
        authorization=authorization,
        idempotency_key=idempotency_key,
        status='pending'
    )
    
    try:
        # Actual API call
        response = target_api.execute(
            action=action.action_type,
            payload=action.payload,
            idempotency_key=idempotency_key
        )
        
        # Record success
        update_execution_event(
            execution_id=execution_id,
            status='success',
            response=response,
            executed_at=datetime.utcnow()
        )
        
        return ExecutionResult(status='success', response=response)
        
    except TimeoutError:
        # Timeout: status uncertain
        update_execution_event(
            execution_id=execution_id,
            status='timeout',
            notes='Execution timed out, actual status unknown'
        )
        return ExecutionResult(status='timeout', execution_id=execution_id)
        
    except Exception as e:
        # Record failure
        update_execution_event(
            execution_id=execution_id,
            status='failed',
            error=str(e)
        )
        return ExecutionResult(status='failed', error=str(e))
```

### Step 4: Audit Logging + Compensation/Rollback Path

Record execution results and prepare recovery paths.

```python
def execute_action_step4_audit(
    execution: ExecutionResult,
    action: ActionRequest
) -> AuditRecord:
    """Audit logging and compensation path preparation"""
    
    # Record audit log
    audit_record = {
        "execution_id": execution.execution_id,
        "action_type": action.action_type,
        "target_system": action.target_system,
        "executor": action.executor,
        "status": execution.status,
        "timestamp": datetime.utcnow().isoformat(),
        "entity_ids": action.entity_ids,
    }
    
    # Plan compensation path
    if execution.status == 'success':
        compensation = plan_compensation(action, execution.response)
        audit_record["compensation_available"] = compensation is not None
        audit_record["compensation_action"] = compensation
    
    # Log to DB
    log_audit(audit_record)
    
    # Create assertion for successful execution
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

### Compensation Action Execution

```sql
-- Record compensation action
INSERT INTO execution_event (
    id, entity_ids, action_type, action_description,
    target_system, request_payload,
    execution_status, verification_status,
    requested_at, executor,
    compensation_action,  -- Reference to original execution
    is_compensation       -- Compensation action flag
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
    'exec-002',  -- Original execution
    TRUE
);
```

## Timeout Handling Protocol

```python
def handle_timeout_execution(execution_id: str):
    """Handle timed-out execution status check"""
    
    execution = get_execution_event(execution_id)
    
    # 1. Query actual status from target system
    actual_status = target_api.get_status(
        idempotency_key=execution.idempotency_key
    )
    
    if actual_status.completed:
        # Actually succeeded
        update_execution_event(
            execution_id=execution_id,
            status='success',
            response=actual_status.result,
            notes='Recovered from timeout, action was successful'
        )
    elif actual_status.in_progress:
        # Still processing
        # Do not retry, wait for completion
        pass
    else:
        # Confirmed failure
        update_execution_event(
            execution_id=execution_id,
            status='failed',
            notes='Recovered from timeout, action failed'
        )
```

## Related Documentation

- [Data Governance](data-governance.md): Separate change paths
- [Decision Convergence Playbook](decision-convergence-playbook.en.md): Decision adoption process
- [PostgreSQL Reference Implementation](../examples/manufacturing-postgres/README.en.md): RLS policy DDL
