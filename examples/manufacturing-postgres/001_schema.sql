-- ============================================================================
-- PostgreSQL 제조 레퍼런스 구현: 스키마 DDL
-- PostgreSQL Manufacturing Reference Implementation: Schema DDL
--
-- All data and identifiers are SYNTHETIC. This schema demonstrates:
-- - L1 source records and L2 shared entities
-- - Bitemporal tracking (occurred_at vs recorded_at)
-- - 5×4 independent information_type × verification_status axes
-- - Cross-system entity resolution via entity_link
-- - Row-Level Security (RLS) policies
-- - Sensitive column masking
-- ============================================================================

-- Schema version tracking
CREATE TABLE ontology_schema_version (
    version         VARCHAR(20) PRIMARY KEY,
    description     TEXT NOT NULL,
    applied_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    applied_by      VARCHAR(100) NOT NULL DEFAULT CURRENT_USER
);

INSERT INTO ontology_schema_version (version, description)
VALUES ('1.0', 'Initial manufacturing reference schema');

-- ============================================================================
-- CUSTOM TYPES
-- ============================================================================

-- Information type enumeration (5 types)
CREATE TYPE information_type_enum AS ENUM (
    'observation',          -- 관측된 사건 / Observed event
    'hypothesis',           -- 가설 또는 추정 / Hypothesis or estimate
    'reviewed_assessment',  -- 근거와 기준으로 검토된 평가 / Assessment reviewed against evidence
    'official_decision',    -- 권한자가 채택한 공식 결정 / Formally adopted judgment
    'execution_result'      -- 실제 실행과 관측된 결과 / Actual action and observed result
);

-- Verification status enumeration (4 statuses)
CREATE TYPE verification_status_enum AS ENUM (
    'unverified',   -- 검증 전 / Not yet verified
    'in_review',    -- 검토 중 / Under review
    'verified',     -- 검증됨 / Verified against evidence
    'disputed'      -- 이의 제기됨 / Disputed
);

-- Entity types for the manufacturing domain
CREATE TYPE entity_type_enum AS ENUM (
    'product',      -- 제품 / Product
    'warehouse',    -- 창고 / Warehouse
    'order',        -- 주문 / Order
    'equipment',    -- 설비 / Equipment
    'inventory'     -- 재고 / Inventory
);

-- ============================================================================
-- L2 CONCEPT DEFINITIONS
-- ============================================================================

-- Definition status enumeration
CREATE TYPE definition_status_enum AS ENUM (
    'draft',        -- 초안: 자동 추출 또는 작성 중 / Draft: auto-extracted or in progress
    'published',    -- 게시됨: 큐레이터 승인 완료 / Published: curator approved
    'deprecated'    -- 폐기됨: 더 이상 사용 안 함 / Deprecated: no longer in use
);

-- L2 concept definition table: shared terms and their definitions
-- NOTE: 'certified'/'published' status is DISTINCT from assertion 'verified' status.
-- Certifying a definition does NOT grant action execution authority.
CREATE TABLE concept_definition (
    id              VARCHAR(100) PRIMARY KEY,
    term            VARCHAR(200) NOT NULL,          -- e.g., "가용 재고", "출고 완료"
    term_en         VARCHAR(200),                   -- English equivalent
    synonyms        TEXT[],                         -- Alternative names

    -- Definition content
    definition_text TEXT NOT NULL,                  -- Human-readable definition
    calculation_formula TEXT,                       -- Business logic description
    sql_expression  TEXT,                           -- Reviewed SQL expression (if applicable)

    -- Source mapping
    source_columns  JSONB,                          -- e.g., [{"table": "inventory", "column": "quantity"}]

    -- Version and certification
    version         VARCHAR(50) NOT NULL DEFAULT '1',
    status          definition_status_enum NOT NULL DEFAULT 'draft',

    -- Certification metadata (distinct from assertion verification)
    certified_by    VARCHAR(200),                   -- Curator who certified
    certified_at    TIMESTAMPTZ,                    -- When certified
    certification_notes TEXT,                       -- Certification rationale

    -- Bitemporal tracking
    valid_from      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_to        TIMESTAMPTZ,
    recorded_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    recorded_by     VARCHAR(100) NOT NULL DEFAULT CURRENT_USER,

    -- Supersession
    supersedes      VARCHAR(100) REFERENCES concept_definition(id),
    superseded_by   VARCHAR(100) REFERENCES concept_definition(id),

    CONSTRAINT concept_definition_valid_period CHECK (valid_to IS NULL OR valid_to > valid_from),
    CONSTRAINT concept_definition_certified_needs_certifier CHECK (
        status != 'published' OR (certified_by IS NOT NULL AND certified_at IS NOT NULL)
    )
);

CREATE INDEX idx_concept_definition_term ON concept_definition(term);
CREATE INDEX idx_concept_definition_status ON concept_definition(status);
CREATE INDEX idx_concept_definition_valid ON concept_definition(valid_from, valid_to);

COMMENT ON TABLE concept_definition IS 'L2 shared concept definitions (terms, formulas, SQL). Certification status is independent of assertion verification.';
COMMENT ON COLUMN concept_definition.status IS 'draft/published/deprecated - distinct from assertion verification_status';
COMMENT ON COLUMN concept_definition.certified_by IS 'Certifier identity - certifying does NOT grant execution authority';

-- ============================================================================
-- L2 SHARED ENTITIES
-- ============================================================================

-- Canonical entity table (L2 shared objects)
CREATE TABLE entity (
    id              VARCHAR(100) PRIMARY KEY,
    entity_type     entity_type_enum NOT NULL,
    name            VARCHAR(500) NOT NULL,
    description     TEXT,
    attributes      JSONB NOT NULL DEFAULT '{}',

    -- Bitemporal tracking
    valid_from      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_to        TIMESTAMPTZ,
    recorded_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    recorded_by     VARCHAR(100) NOT NULL DEFAULT CURRENT_USER,

    -- Version tracking
    version         INTEGER NOT NULL DEFAULT 1,

    CONSTRAINT entity_valid_period CHECK (valid_to IS NULL OR valid_to > valid_from)
);

CREATE INDEX idx_entity_type ON entity(entity_type);
CREATE INDEX idx_entity_valid_from ON entity(valid_from);
CREATE INDEX idx_entity_recorded_at ON entity(recorded_at);

-- ============================================================================
-- CROSS-SYSTEM ENTITY RESOLUTION
-- ============================================================================

-- Entity link table: maps source system IDs to canonical L2 entity IDs
CREATE TABLE entity_link (
    id              BIGSERIAL PRIMARY KEY,
    source_system   VARCHAR(100) NOT NULL,  -- e.g., 'erp', 'wms', 'mes', 'sensor'
    source_id       VARCHAR(200) NOT NULL,  -- ID in the source system
    entity_id       VARCHAR(100) NOT NULL REFERENCES entity(id),
    entity_type     entity_type_enum NOT NULL,

    -- Confidence and metadata
    confidence      DECIMAL(3,2) CHECK (confidence >= 0 AND confidence <= 1),
    link_method     VARCHAR(100),           -- e.g., 'manual', 'fuzzy_match', 'rule_based'

    -- Bitemporal tracking
    valid_from      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_to        TIMESTAMPTZ,
    recorded_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    recorded_by     VARCHAR(100) NOT NULL DEFAULT CURRENT_USER,

    CONSTRAINT entity_link_unique UNIQUE (source_system, source_id, valid_from),
    CONSTRAINT entity_link_valid_period CHECK (valid_to IS NULL OR valid_to > valid_from)
);

CREATE INDEX idx_entity_link_source ON entity_link(source_system, source_id);
CREATE INDEX idx_entity_link_entity ON entity_link(entity_id);

-- ============================================================================
-- L1 SOURCE RECORDS
-- ============================================================================

-- Source record table: original L1 records from various systems
CREATE TABLE source_record (
    id              BIGSERIAL PRIMARY KEY,
    source_system   VARCHAR(100) NOT NULL,
    source_id       VARCHAR(200),           -- Original ID in source system
    record_type     VARCHAR(100) NOT NULL,  -- e.g., 'sensor_log', 'erp_event', 'manual_entry'

    -- Full original payload
    payload         JSONB NOT NULL,

    -- Bitemporal tracking
    occurred_at     TIMESTAMPTZ,            -- When the event actually occurred (may be NULL if unknown)
    recorded_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),  -- When we recorded it

    -- Collection context
    collector       VARCHAR(200),           -- Who/what collected this record
    collection_method VARCHAR(100),         -- e.g., 'api', 'file_import', 'manual'

    -- Data quality indicators
    completeness    DECIMAL(3,2) CHECK (completeness >= 0 AND completeness <= 1),
    known_issues    TEXT[]
);

CREATE INDEX idx_source_record_system ON source_record(source_system);
CREATE INDEX idx_source_record_occurred ON source_record(occurred_at);
CREATE INDEX idx_source_record_recorded ON source_record(recorded_at);
CREATE INDEX idx_source_record_payload ON source_record USING GIN (payload);

-- ============================================================================
-- ASSERTIONS (5×4 INDEPENDENT AXES)
-- ============================================================================

-- Main assertion table with strict CHECK constraints
CREATE TABLE assertion (
    id                  VARCHAR(100) PRIMARY KEY,
    entity_ids          VARCHAR(100)[] NOT NULL,
    statement           TEXT NOT NULL,

    -- 5×4 independent axes
    information_type    information_type_enum NOT NULL,
    verification_status verification_status_enum NOT NULL,

    -- Verification evidence (required when verified)
    verification_evidence JSONB,
    verification_scope  TEXT,
    verification_method TEXT,

    -- Authorship and provenance
    author_or_model     VARCHAR(200) NOT NULL,

    -- Source references
    source_refs         JSONB NOT NULL DEFAULT '[]',

    -- Semantic context
    semantic_context    JSONB,

    -- Bitemporal tracking
    occurred_at         TIMESTAMPTZ,        -- When the asserted event occurred
    recorded_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    -- Version tracking
    version             VARCHAR(50) NOT NULL DEFAULT '1',
    supersedes          VARCHAR(100) REFERENCES assertion(id),

    -- CHECK: verified status requires evidence
    CONSTRAINT assertion_verified_needs_evidence CHECK (
        verification_status != 'verified' OR
        (verification_evidence IS NOT NULL AND
         jsonb_array_length(COALESCE(verification_evidence->'evidence_refs', '[]'::jsonb)) > 0)
    )
);

CREATE INDEX idx_assertion_entity ON assertion USING GIN (entity_ids);
CREATE INDEX idx_assertion_type ON assertion(information_type);
CREATE INDEX idx_assertion_status ON assertion(verification_status);
CREATE INDEX idx_assertion_recorded ON assertion(recorded_at);
CREATE INDEX idx_assertion_author ON assertion(author_or_model);

-- ============================================================================
-- INTERPRETATIONS (SEPARATE FROM SHARED FACTS)
-- ============================================================================

-- Interpretation table: department/AI assessments that don't overwrite shared facts
CREATE TABLE interpretation (
    id                  VARCHAR(100) PRIMARY KEY,
    entity_ids          VARCHAR(100)[] NOT NULL,

    -- Interpretation content
    statement           TEXT NOT NULL,
    purpose             VARCHAR(200) NOT NULL,  -- e.g., 'delivery_risk', 'recurrence_risk'
    criteria            TEXT NOT NULL,          -- Basis for the interpretation

    -- Independent typing and status
    information_type    information_type_enum NOT NULL,
    verification_status verification_status_enum NOT NULL,

    -- Verification evidence
    verification_evidence JSONB,

    -- Attribution
    author_department   VARCHAR(100) NOT NULL,
    author_or_model     VARCHAR(200) NOT NULL,

    -- Source references
    source_refs         JSONB NOT NULL DEFAULT '[]',

    -- Bitemporal tracking
    assessed_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),  -- When assessment was made
    recorded_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    -- Validity period
    valid_from          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_to            TIMESTAMPTZ,

    -- Version tracking
    version             VARCHAR(50) NOT NULL DEFAULT '1',

    CONSTRAINT interpretation_valid_period CHECK (valid_to IS NULL OR valid_to > valid_from),
    CONSTRAINT interpretation_verified_needs_evidence CHECK (
        verification_status != 'verified' OR verification_evidence IS NOT NULL
    )
);

CREATE INDEX idx_interpretation_entity ON interpretation USING GIN (entity_ids);
CREATE INDEX idx_interpretation_dept ON interpretation(author_department);
CREATE INDEX idx_interpretation_purpose ON interpretation(purpose);

-- ============================================================================
-- DECISION EVENTS
-- ============================================================================

-- Decision event table: official decisions by authorized parties
CREATE TABLE decision_event (
    id                  VARCHAR(100) PRIMARY KEY,
    entity_ids          VARCHAR(100)[] NOT NULL,

    -- Decision content
    decision_type       VARCHAR(100) NOT NULL,  -- e.g., 'restart', 'hold', 'escalate'
    decision_statement  TEXT NOT NULL,
    rationale           TEXT,

    -- Authorization
    authority           VARCHAR(200) NOT NULL,  -- Who/what authorized this decision
    authority_level     VARCHAR(50),            -- e.g., 'committee', 'manager', 'automated'

    -- Status tracking
    verification_status verification_status_enum NOT NULL DEFAULT 'unverified',

    -- Validity and supersession
    effective_from      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    effective_to        TIMESTAMPTZ,
    supersedes          VARCHAR(100) REFERENCES decision_event(id),
    superseded_by       VARCHAR(100) REFERENCES decision_event(id),

    -- Withdrawal conditions
    withdrawal_conditions TEXT,

    -- Bitemporal tracking
    decided_at          TIMESTAMPTZ NOT NULL,   -- When the decision was made
    recorded_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    -- Supporting evidence
    supporting_refs     JSONB NOT NULL DEFAULT '[]',

    CONSTRAINT decision_valid_period CHECK (effective_to IS NULL OR effective_to > effective_from)
);

CREATE INDEX idx_decision_entity ON decision_event USING GIN (entity_ids);
CREATE INDEX idx_decision_type ON decision_event(decision_type);
CREATE INDEX idx_decision_effective ON decision_event(effective_from, effective_to);

-- ============================================================================
-- EXECUTION EVENTS
-- ============================================================================

-- Execution event table: actual actions and their observed results
CREATE TABLE execution_event (
    id                  VARCHAR(100) PRIMARY KEY,
    entity_ids          VARCHAR(100)[] NOT NULL,

    -- Execution details
    action_type         VARCHAR(100) NOT NULL,  -- e.g., 'create_work_order', 'update_inventory'
    action_description  TEXT NOT NULL,

    -- Target system
    target_system       VARCHAR(100) NOT NULL,
    target_endpoint     VARCHAR(500),

    -- Request/response
    request_payload     JSONB,
    response_payload    JSONB,

    -- Idempotency
    idempotency_key     VARCHAR(200) UNIQUE,

    -- Status
    execution_status    VARCHAR(50) NOT NULL,   -- e.g., 'pending', 'success', 'failed', 'timeout', 'unknown'
    verification_status verification_status_enum NOT NULL DEFAULT 'unverified',

    -- Timing
    requested_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    executed_at         TIMESTAMPTZ,
    completed_at        TIMESTAMPTZ,

    -- Recorded timing
    recorded_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    -- Executor
    executor            VARCHAR(200) NOT NULL,

    -- Related decision
    decision_ref        VARCHAR(100) REFERENCES decision_event(id),

    -- Recovery
    compensation_action VARCHAR(100) REFERENCES execution_event(id),
    is_compensation     BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE INDEX idx_execution_entity ON execution_event USING GIN (entity_ids);
CREATE INDEX idx_execution_status ON execution_event(execution_status);
CREATE INDEX idx_execution_idempotency ON execution_event(idempotency_key);
CREATE INDEX idx_execution_requested ON execution_event(requested_at);

-- ============================================================================
-- AUDIT LOG
-- ============================================================================

-- Audit log for all changes
CREATE TABLE audit_log (
    id              BIGSERIAL PRIMARY KEY,
    table_name      VARCHAR(100) NOT NULL,
    record_id       VARCHAR(200) NOT NULL,
    operation       VARCHAR(10) NOT NULL,       -- INSERT, UPDATE, DELETE
    old_values      JSONB,
    new_values      JSONB,
    changed_by      VARCHAR(100) NOT NULL DEFAULT CURRENT_USER,
    changed_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    client_ip       INET,
    application     VARCHAR(200)
);

CREATE INDEX idx_audit_table ON audit_log(table_name);
CREATE INDEX idx_audit_record ON audit_log(record_id);
CREATE INDEX idx_audit_time ON audit_log(changed_at);

-- ============================================================================
-- ROW-LEVEL SECURITY (RLS) POLICIES
-- ============================================================================

-- Enable RLS on sensitive tables
ALTER TABLE source_record ENABLE ROW LEVEL SECURITY;
ALTER TABLE assertion ENABLE ROW LEVEL SECURITY;
ALTER TABLE interpretation ENABLE ROW LEVEL SECURITY;
ALTER TABLE decision_event ENABLE ROW LEVEL SECURITY;
ALTER TABLE execution_event ENABLE ROW LEVEL SECURITY;

-- Create roles
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'ontology_admin') THEN
        CREATE ROLE ontology_admin;
    END IF;
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'ontology_reader') THEN
        CREATE ROLE ontology_reader;
    END IF;
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'ontology_writer') THEN
        CREATE ROLE ontology_writer;
    END IF;
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'production_dept') THEN
        CREATE ROLE production_dept;
    END IF;
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'maintenance_dept') THEN
        CREATE ROLE maintenance_dept;
    END IF;
END
$$;

-- Admin can see everything
CREATE POLICY admin_all_source ON source_record TO ontology_admin USING (true);
CREATE POLICY admin_all_assertion ON assertion TO ontology_admin USING (true);
CREATE POLICY admin_all_interpretation ON interpretation TO ontology_admin USING (true);
CREATE POLICY admin_all_decision ON decision_event TO ontology_admin USING (true);
CREATE POLICY admin_all_execution ON execution_event TO ontology_admin USING (true);

-- Readers can see all L2 entities and assertions but limited L1 sources
CREATE POLICY reader_entity ON entity FOR SELECT TO ontology_reader USING (true);
CREATE POLICY reader_assertion ON assertion FOR SELECT TO ontology_reader USING (true);
CREATE POLICY reader_interpretation ON interpretation FOR SELECT TO ontology_reader USING (true);
CREATE POLICY reader_decision ON decision_event FOR SELECT TO ontology_reader USING (true);

-- Source records require specific grants
CREATE POLICY reader_source_limited ON source_record FOR SELECT TO ontology_reader
    USING (source_system NOT IN ('confidential', 'pii'));

-- Department-specific policies
CREATE POLICY production_own_interpretation ON interpretation FOR ALL TO production_dept
    USING (author_department = 'production')
    WITH CHECK (author_department = 'production');

CREATE POLICY maintenance_own_interpretation ON interpretation FOR ALL TO maintenance_dept
    USING (author_department = 'maintenance')
    WITH CHECK (author_department = 'maintenance');

-- ============================================================================
-- SOURCE-ACL INHERITANCE FOR DERIVED ASSERTIONS
-- ============================================================================

-- Function to get the strictest source ACL from source_refs
CREATE OR REPLACE FUNCTION get_strictest_source_acl(p_source_refs JSONB)
RETURNS TEXT[] AS $$
DECLARE
    v_acls TEXT[] := ARRAY[]::TEXT[];
    v_ref JSONB;
    v_source_system TEXT;
BEGIN
    IF p_source_refs IS NULL OR jsonb_array_length(p_source_refs) = 0 THEN
        RETURN v_acls;
    END IF;

    FOR v_ref IN SELECT * FROM jsonb_array_elements(p_source_refs)
    LOOP
        SELECT source_system INTO v_source_system
        FROM source_record
        WHERE id::text = (v_ref->>'source_id')
           OR source_id = (v_ref->>'source_id')
        LIMIT 1;

        IF v_source_system IN ('confidential', 'pii', 'financial') THEN
            v_acls := array_append(v_acls, v_source_system);
        END IF;
    END LOOP;

    RETURN v_acls;
END;
$$ LANGUAGE plpgsql STABLE;

-- Strict propagation policy: derived assertions inherit strictest source ACL
-- Uncomment to enable strict propagation (Helix-style)
-- CREATE POLICY strict_propagation_assertion ON assertion
--     FOR SELECT
--     TO ontology_reader
--     USING (
--         array_length(get_strictest_source_acl(source_refs), 1) IS NULL
--         OR array_length(get_strictest_source_acl(source_refs), 1) = 0
--         OR pg_has_role(CURRENT_USER, 'ontology_admin', 'member')
--     );

-- View with masked source refs for Unity-style (definition-visible, link-masked)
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
    a.version,
    CASE
        WHEN array_length(get_strictest_source_acl(a.source_refs), 1) > 0
        THEN jsonb_build_array(jsonb_build_object(
            'source_id', 'RESTRICTED',
            'availability', 'access_required',
            'masked_count', jsonb_array_length(a.source_refs)
        ))
        ELSE a.source_refs
    END AS source_refs
FROM assertion a;

COMMENT ON VIEW assertion_with_masked_refs IS 'Unity-style: concept definitions visible, restricted source links masked';

-- ============================================================================
-- SENSITIVE COLUMN MASKING VIEWS
-- ============================================================================

-- View that masks potentially sensitive source record fields
CREATE OR REPLACE VIEW source_record_masked AS
SELECT
    id,
    source_system,
    source_id,
    record_type,
    -- Mask payload fields that might contain PII
    CASE
        WHEN source_system = 'pii' THEN '{"masked": true}'::jsonb
        ELSE payload - 'personal_data' - 'contact_info'
    END AS payload,
    occurred_at,
    recorded_at,
    collector,
    collection_method,
    completeness,
    known_issues
FROM source_record;

-- View that masks execution request/response details
CREATE OR REPLACE VIEW execution_event_masked AS
SELECT
    id,
    entity_ids,
    action_type,
    action_description,
    target_system,
    -- Mask detailed payloads
    CASE WHEN request_payload IS NOT NULL THEN '{"present": true}'::jsonb ELSE NULL END AS request_summary,
    CASE WHEN response_payload IS NOT NULL THEN '{"present": true}'::jsonb ELSE NULL END AS response_summary,
    execution_status,
    verification_status,
    requested_at,
    executed_at,
    completed_at,
    recorded_at,
    executor,
    decision_ref,
    is_compensation
FROM execution_event;

-- ============================================================================
-- HELPER FUNCTIONS
-- ============================================================================

-- Function to check if all 20 type/status combinations are valid
CREATE OR REPLACE FUNCTION validate_type_status_combination(
    p_type information_type_enum,
    p_status verification_status_enum
) RETURNS BOOLEAN AS $$
BEGIN
    -- All 20 combinations are valid by design
    RETURN TRUE;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- Function to resolve entity from any source system ID
CREATE OR REPLACE FUNCTION resolve_entity(
    p_source_system VARCHAR(100),
    p_source_id VARCHAR(200),
    p_as_of TIMESTAMPTZ DEFAULT NOW()
) RETURNS VARCHAR(100) AS $$
DECLARE
    v_entity_id VARCHAR(100);
BEGIN
    SELECT entity_id INTO v_entity_id
    FROM entity_link
    WHERE source_system = p_source_system
      AND source_id = p_source_id
      AND valid_from <= p_as_of
      AND (valid_to IS NULL OR valid_to > p_as_of)
    ORDER BY valid_from DESC
    LIMIT 1;

    RETURN v_entity_id;
END;
$$ LANGUAGE plpgsql STABLE;

-- Function to get current effective decision for an entity
CREATE OR REPLACE FUNCTION get_effective_decision(
    p_entity_id VARCHAR(100),
    p_decision_type VARCHAR(100),
    p_as_of TIMESTAMPTZ DEFAULT NOW()
) RETURNS TABLE (
    decision_id VARCHAR(100),
    decision_statement TEXT,
    authority VARCHAR(200),
    effective_from TIMESTAMPTZ
) AS $$
BEGIN
    RETURN QUERY
    SELECT d.id, d.decision_statement, d.authority, d.effective_from
    FROM decision_event d
    WHERE p_entity_id = ANY(d.entity_ids)
      AND d.decision_type = p_decision_type
      AND d.effective_from <= p_as_of
      AND (d.effective_to IS NULL OR d.effective_to > p_as_of)
      AND d.superseded_by IS NULL
    ORDER BY d.effective_from DESC
    LIMIT 1;
END;
$$ LANGUAGE plpgsql STABLE;

-- Audit trigger function
CREATE OR REPLACE FUNCTION audit_trigger_func() RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO audit_log (table_name, record_id, operation, new_values)
        VALUES (TG_TABLE_NAME, NEW.id::text, 'INSERT', to_jsonb(NEW));
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO audit_log (table_name, record_id, operation, old_values, new_values)
        VALUES (TG_TABLE_NAME, NEW.id::text, 'UPDATE', to_jsonb(OLD), to_jsonb(NEW));
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO audit_log (table_name, record_id, operation, old_values)
        VALUES (TG_TABLE_NAME, OLD.id::text, 'DELETE', to_jsonb(OLD));
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- Apply audit triggers
CREATE TRIGGER audit_entity AFTER INSERT OR UPDATE OR DELETE ON entity
    FOR EACH ROW EXECUTE FUNCTION audit_trigger_func();

CREATE TRIGGER audit_assertion AFTER INSERT OR UPDATE OR DELETE ON assertion
    FOR EACH ROW EXECUTE FUNCTION audit_trigger_func();

CREATE TRIGGER audit_decision AFTER INSERT OR UPDATE OR DELETE ON decision_event
    FOR EACH ROW EXECUTE FUNCTION audit_trigger_func();

CREATE TRIGGER audit_execution AFTER INSERT OR UPDATE OR DELETE ON execution_event
    FOR EACH ROW EXECUTE FUNCTION audit_trigger_func();

-- ============================================================================
-- COMMENTS
-- ============================================================================

COMMENT ON TABLE ontology_schema_version IS 'Tracks schema versions for migration management';
COMMENT ON TABLE entity IS 'L2 canonical shared entities (product, warehouse, order, equipment)';
COMMENT ON TABLE entity_link IS 'Maps source system IDs to canonical L2 entity IDs for cross-system resolution';
COMMENT ON TABLE source_record IS 'L1 original source records from various systems';
COMMENT ON TABLE assertion IS 'Claims with independent 5×4 information_type/verification_status axes';
COMMENT ON TABLE interpretation IS 'Department/AI assessments that remain separate from shared facts';
COMMENT ON TABLE decision_event IS 'Official decisions by authorized parties';
COMMENT ON TABLE execution_event IS 'Actual execution actions and their observed results';
COMMENT ON TABLE audit_log IS 'Audit trail for all changes to core tables';
