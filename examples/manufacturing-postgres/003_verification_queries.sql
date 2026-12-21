-- ============================================================================
-- PostgreSQL 제조 레퍼런스 구현: 검증 및 데모 쿼리
-- PostgreSQL Manufacturing Reference Implementation: Verification and Demo Queries
-- ============================================================================

\echo '============================================================================'
\echo '1. Schema Version Check'
\echo '============================================================================'

SELECT version, description, applied_at, applied_by 
FROM ontology_schema_version 
ORDER BY applied_at DESC;

\echo ''
\echo '============================================================================'
\echo '2. Entity Summary'
\echo '============================================================================'

SELECT entity_type, COUNT(*) as count
FROM entity
GROUP BY entity_type
ORDER BY entity_type;

\echo ''
\echo '============================================================================'
\echo '3. Entity Link Cross-System Resolution Demo'
\echo '============================================================================'

-- Show how the same product is linked across ERP, WMS, and other systems
SELECT 
    e.id as canonical_id,
    e.name as entity_name,
    el.source_system,
    el.source_id,
    el.confidence,
    el.link_method
FROM entity e
JOIN entity_link el ON e.id = el.entity_id
WHERE e.entity_type = 'product'
ORDER BY e.id, el.source_system;

\echo ''
\echo '-- Resolve entity from any source system ID:'
SELECT resolve_entity('erp', 'PRD-001') as erp_resolution;
SELECT resolve_entity('wms', 'ITEM-001') as wms_resolution;
SELECT resolve_entity('sensor', 'MACHINE-DEMO') as sensor_resolution;

\echo ''
\echo '============================================================================'
\echo '4. 5×4 Independent Axes Verification'
\echo '============================================================================'

-- Count assertions by information_type and verification_status
SELECT 
    information_type,
    verification_status,
    COUNT(*) as count
FROM assertion
GROUP BY information_type, verification_status
ORDER BY information_type, verification_status;

\echo ''
\echo '-- Verify all 20 combinations are present:'
WITH all_combinations AS (
    SELECT t.type, s.status
    FROM unnest(ARRAY['observation', 'hypothesis', 'reviewed_assessment', 'official_decision', 'execution_result']) AS t(type),
         unnest(ARRAY['unverified', 'in_review', 'verified', 'disputed']) AS s(status)
),
existing_combinations AS (
    SELECT DISTINCT information_type::text, verification_status::text
    FROM assertion
)
SELECT 
    ac.type as information_type,
    ac.status as verification_status,
    CASE WHEN ec.information_type IS NOT NULL THEN 'EXISTS' ELSE 'MISSING' END as presence
FROM all_combinations ac
LEFT JOIN existing_combinations ec 
    ON ac.type = ec.information_type AND ac.status = ec.verification_status
ORDER BY ac.type, ac.status;

\echo ''
\echo '============================================================================'
\echo '5. Bitemporal Query Examples'
\echo '============================================================================'

-- Events that occurred at a specific time vs when they were recorded
SELECT 
    id,
    statement,
    information_type,
    occurred_at as "When it happened",
    recorded_at as "When we recorded it",
    recorded_at - occurred_at as "Recording delay"
FROM assertion
WHERE occurred_at IS NOT NULL
ORDER BY occurred_at
LIMIT 10;

\echo ''
\echo '-- Late-arriving data detection (recorded significantly after occurrence):'
SELECT 
    id,
    statement,
    occurred_at,
    recorded_at,
    EXTRACT(EPOCH FROM (recorded_at - occurred_at))/60 as delay_minutes
FROM assertion
WHERE occurred_at IS NOT NULL
  AND recorded_at - occurred_at > INTERVAL '30 minutes'
ORDER BY recorded_at - occurred_at DESC;

\echo ''
\echo '============================================================================'
\echo '6. Interpretation vs Shared Fact Separation'
\echo '============================================================================'

-- Show how different departments have different interpretations of the same event
SELECT 
    i.author_department,
    i.purpose,
    i.statement,
    i.criteria,
    i.verification_status
FROM interpretation i
WHERE 'equipment-001' = ANY(i.entity_ids)
ORDER BY i.author_department;

\echo ''
\echo '-- Compare with the shared assertion:'
SELECT 
    a.id,
    a.statement,
    a.information_type,
    a.verification_status,
    a.author_or_model
FROM assertion a
WHERE 'equipment-001' = ANY(a.entity_ids)
  AND a.information_type = 'observation'
  AND a.verification_status = 'verified'
LIMIT 1;

\echo ''
\echo '============================================================================'
\echo '7. Decision Event Timeline with Supersession'
\echo '============================================================================'

SELECT 
    d.id,
    d.decision_type,
    d.decision_statement,
    d.authority,
    d.verification_status,
    d.effective_from,
    d.effective_to,
    d.supersedes,
    d.superseded_by,
    CASE 
        WHEN d.superseded_by IS NOT NULL THEN 'SUPERSEDED'
        WHEN d.effective_to IS NOT NULL AND d.effective_to < NOW() THEN 'EXPIRED'
        ELSE 'CURRENT'
    END as status
FROM decision_event d
ORDER BY d.effective_from;

\echo ''
\echo '-- Get current effective decision for equipment-001 restart:'
SELECT * FROM get_effective_decision('equipment-001', 'restart');
SELECT * FROM get_effective_decision('equipment-001', 'hold');

\echo ''
\echo '============================================================================'
\echo '8. Execution Event Status Summary'
\echo '============================================================================'

SELECT 
    e.id,
    e.action_type,
    e.target_system,
    e.execution_status,
    e.verification_status,
    e.requested_at,
    e.executed_at,
    e.completed_at,
    e.idempotency_key,
    CASE 
        WHEN e.execution_status = 'timeout' THEN 'Check status before retry'
        WHEN e.execution_status = 'success' AND e.verification_status = 'verified' THEN 'Confirmed'
        ELSE 'Needs attention'
    END as action_needed
FROM execution_event e
ORDER BY e.requested_at;

\echo ''
\echo '============================================================================'
\echo '9. Source Record Completeness and Issues'
\echo '============================================================================'

SELECT 
    sr.source_system,
    sr.record_type,
    sr.completeness,
    sr.known_issues,
    sr.occurred_at,
    sr.recorded_at
FROM source_record sr
ORDER BY sr.recorded_at;

\echo ''
\echo '-- Records with known issues:'
SELECT 
    id,
    source_system,
    record_type,
    array_to_string(known_issues, '; ') as issues
FROM source_record
WHERE known_issues IS NOT NULL AND array_length(known_issues, 1) > 0;

\echo ''
\echo '============================================================================'
\echo '10. Verified Claims with Evidence'
\echo '============================================================================'

SELECT 
    a.id,
    a.information_type,
    LEFT(a.statement, 60) as statement_preview,
    a.verification_scope,
    a.verification_method,
    jsonb_array_length(a.verification_evidence->'evidence_refs') as evidence_count
FROM assertion a
WHERE a.verification_status = 'verified'
ORDER BY a.recorded_at;

\echo ''
\echo '============================================================================'
\echo '11. Disputed Claims Summary'
\echo '============================================================================'

SELECT 
    a.id,
    a.information_type,
    a.statement,
    a.author_or_model as disputed_author,
    a.source_refs
FROM assertion a
WHERE a.verification_status = 'disputed'
ORDER BY a.recorded_at;

\echo ''
\echo '============================================================================'
\echo '12. Audit Log Sample'
\echo '============================================================================'

SELECT 
    table_name,
    record_id,
    operation,
    changed_by,
    changed_at
FROM audit_log
ORDER BY changed_at DESC
LIMIT 10;

\echo ''
\echo '============================================================================'
\echo '13. RLS Policy Test (requires role switching)'
\echo '============================================================================'

-- Note: These tests require actual role switching which may not work in all environments
\echo '-- To test RLS policies, run:'
\echo '--   SET ROLE production_dept;'
\echo '--   SELECT * FROM interpretation; -- Should only see production dept rows'
\echo '--   RESET ROLE;'

-- Show current user and what they can see
SELECT CURRENT_USER as current_user, 
       (SELECT COUNT(*) FROM interpretation) as total_interpretations,
       (SELECT COUNT(*) FROM source_record) as total_source_records;

\echo ''
\echo '============================================================================'
\echo '14. Masked View Examples'
\echo '============================================================================'

SELECT 
    id,
    source_system,
    record_type,
    payload as masked_payload,
    occurred_at
FROM source_record_masked
LIMIT 5;

\echo ''
\echo '============================================================================'
\echo '15. 40-Minute Outage Scenario Summary'
\echo '============================================================================'

\echo '-- Timeline of events for MACHINE-DEMO outage:'
WITH outage_timeline AS (
    -- Source records
    SELECT 
        'source_record' as record_type,
        sr.id::text,
        COALESCE(sr.occurred_at, sr.recorded_at) as event_time,
        sr.payload->>'event_type' as event,
        sr.source_system as source
    FROM source_record sr
    WHERE sr.payload->>'equipment_id' = 'MACHINE-DEMO'
      OR sr.payload->'related_equipment' = '"MACHINE-DEMO"'
    
    UNION ALL
    
    -- Assertions
    SELECT 
        'assertion' as record_type,
        a.id,
        COALESCE(a.occurred_at, a.recorded_at) as event_time,
        a.information_type::text || '/' || a.verification_status::text as event,
        a.author_or_model as source
    FROM assertion a
    WHERE 'equipment-001' = ANY(a.entity_ids)
    
    UNION ALL
    
    -- Decisions
    SELECT 
        'decision' as record_type,
        d.id,
        d.decided_at as event_time,
        d.decision_type as event,
        d.authority as source
    FROM decision_event d
    WHERE 'equipment-001' = ANY(d.entity_ids)
    
    UNION ALL
    
    -- Executions
    SELECT 
        'execution' as record_type,
        e.id,
        e.requested_at as event_time,
        e.action_type || ' (' || e.execution_status || ')' as event,
        e.executor as source
    FROM execution_event e
    WHERE 'equipment-001' = ANY(e.entity_ids)
)
SELECT 
    record_type,
    id,
    event_time,
    event,
    source
FROM outage_timeline
ORDER BY event_time
LIMIT 25;

\echo ''
\echo '============================================================================'
\echo 'Verification Complete'
\echo '============================================================================'
