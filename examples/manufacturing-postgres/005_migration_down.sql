-- ============================================================================
-- PostgreSQL 제조 레퍼런스 구현: 스키마 롤백 1.1 → 1.0
-- PostgreSQL Manufacturing Reference Implementation: Schema Rollback 1.1 → 1.0
-- 
-- WARNING: This rollback will drop TTL and re-review data. Ensure backup before running.
-- ============================================================================

BEGIN;

-- Verify current version
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ontology_schema_version 
        WHERE version = '1.1'
    ) THEN
        RAISE EXCEPTION 'Rollback requires schema version 1.1';
    END IF;
END
$$;

\echo 'Starting rollback from 1.1 to 1.0...'

-- ============================================================================
-- 1. Drop re-review tracking
-- ============================================================================

DROP VIEW IF EXISTS pending_re_reviews;
DROP FUNCTION IF EXISTS queue_ttl_expiry_reviews();
DROP TRIGGER IF EXISTS source_record_correction_trigger ON source_record;
DROP FUNCTION IF EXISTS trigger_source_correction_review();
DROP TABLE IF EXISTS re_review_queue;

\echo '  - Re-review tracking removed'

-- ============================================================================
-- 2. Remove source correction tracking from assertion
-- ============================================================================

ALTER TABLE assertion
DROP COLUMN IF EXISTS source_corrected_at,
DROP COLUMN IF EXISTS correction_affects_status,
DROP COLUMN IF EXISTS requires_re_verification;

\echo '  - Assertion source correction tracking removed'

-- ============================================================================
-- 3. Remove TTL and convergence from interpretation
-- ============================================================================

ALTER TABLE interpretation
DROP CONSTRAINT IF EXISTS interpretation_convergence_status_check,
DROP COLUMN IF EXISTS ttl_days,
DROP COLUMN IF EXISTS expires_at,
DROP COLUMN IF EXISTS converged_to_decision,
DROP COLUMN IF EXISTS convergence_status;

\echo '  - Interpretation TTL and convergence removed'

-- ============================================================================
-- 4. Remove TTL support from decision_event
-- ============================================================================

ALTER TABLE decision_event
DROP COLUMN IF EXISTS ttl_days,
DROP COLUMN IF EXISTS auto_expire,
DROP COLUMN IF EXISTS requires_re_review_at,
DROP COLUMN IF EXISTS re_review_reason;

\echo '  - Decision TTL support removed'

-- ============================================================================
-- 5. Remove schema version record
-- ============================================================================

DELETE FROM ontology_schema_version WHERE version = '1.1';

\echo '  - Schema version 1.1 record removed'

COMMIT;

\echo ''
\echo 'Rollback 1.1 → 1.0 completed successfully'
\echo 'Current schema version:'
SELECT version, description, applied_at FROM ontology_schema_version ORDER BY applied_at DESC LIMIT 1;
