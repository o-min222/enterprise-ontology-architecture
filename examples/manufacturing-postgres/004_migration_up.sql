-- ============================================================================
-- PostgreSQL 제조 레퍼런스 구현: 스키마 마이그레이션 1.0 → 1.1
-- PostgreSQL Manufacturing Reference Implementation: Schema Migration 1.0 → 1.1
-- 
-- Changes in 1.1:
-- - Add TTL (time-to-live) support for decisions and interpretations
-- - Add automatic re-review trigger for expired evidence
-- - Add convergence tracking for interpretations → decisions
-- ============================================================================

BEGIN;

-- Verify current version
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ontology_schema_version 
        WHERE version = '1.0'
    ) THEN
        RAISE EXCEPTION 'Migration requires schema version 1.0';
    END IF;
END
$$;

-- ============================================================================
-- 1. Add TTL support to decision_event
-- ============================================================================

ALTER TABLE decision_event 
ADD COLUMN IF NOT EXISTS ttl_days INTEGER,
ADD COLUMN IF NOT EXISTS auto_expire BOOLEAN DEFAULT FALSE,
ADD COLUMN IF NOT EXISTS requires_re_review_at TIMESTAMPTZ,
ADD COLUMN IF NOT EXISTS re_review_reason TEXT;

COMMENT ON COLUMN decision_event.ttl_days IS 'Time-to-live in days; NULL means no automatic expiration';
COMMENT ON COLUMN decision_event.auto_expire IS 'Whether the decision auto-expires after TTL';
COMMENT ON COLUMN decision_event.requires_re_review_at IS 'When this decision needs re-review';
COMMENT ON COLUMN decision_event.re_review_reason IS 'Reason for re-review requirement';

-- ============================================================================
-- 2. Add TTL and convergence tracking to interpretation
-- ============================================================================

ALTER TABLE interpretation
ADD COLUMN IF NOT EXISTS ttl_days INTEGER,
ADD COLUMN IF NOT EXISTS expires_at TIMESTAMPTZ,
ADD COLUMN IF NOT EXISTS converged_to_decision VARCHAR(100) REFERENCES decision_event(id),
ADD COLUMN IF NOT EXISTS convergence_status VARCHAR(50) DEFAULT 'independent';

-- Add check constraint for convergence_status
ALTER TABLE interpretation 
ADD CONSTRAINT interpretation_convergence_status_check 
CHECK (convergence_status IN ('independent', 'proposed', 'accepted', 'rejected', 'superseded'));

COMMENT ON COLUMN interpretation.ttl_days IS 'Time-to-live in days for this interpretation';
COMMENT ON COLUMN interpretation.expires_at IS 'When this interpretation expires';
COMMENT ON COLUMN interpretation.converged_to_decision IS 'If accepted, the decision this interpretation contributed to';
COMMENT ON COLUMN interpretation.convergence_status IS 'Status in convergence workflow: independent, proposed, accepted, rejected, superseded';

-- ============================================================================
-- 3. Add source correction tracking to assertion
-- ============================================================================

ALTER TABLE assertion
ADD COLUMN IF NOT EXISTS source_corrected_at TIMESTAMPTZ,
ADD COLUMN IF NOT EXISTS correction_affects_status BOOLEAN DEFAULT FALSE,
ADD COLUMN IF NOT EXISTS requires_re_verification BOOLEAN DEFAULT FALSE;

COMMENT ON COLUMN assertion.source_corrected_at IS 'When underlying source was corrected';
COMMENT ON COLUMN assertion.correction_affects_status IS 'Whether the correction materially affects this assertion';
COMMENT ON COLUMN assertion.requires_re_verification IS 'Whether this assertion needs re-verification after source correction';

-- ============================================================================
-- 4. Create re-review tracking table
-- ============================================================================

CREATE TABLE IF NOT EXISTS re_review_queue (
    id              BIGSERIAL PRIMARY KEY,
    target_table    VARCHAR(50) NOT NULL,
    target_id       VARCHAR(100) NOT NULL,
    trigger_type    VARCHAR(50) NOT NULL,  -- 'ttl_expiry', 'source_correction', 'decision_superseded'
    trigger_ref     VARCHAR(200),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    due_at          TIMESTAMPTZ NOT NULL,
    assigned_to     VARCHAR(100),
    completed_at    TIMESTAMPTZ,
    resolution      VARCHAR(50),  -- 'renewed', 'expired', 'corrected', 'dismissed'
    notes           TEXT,
    
    CONSTRAINT re_review_valid_target CHECK (target_table IN ('assertion', 'interpretation', 'decision_event')),
    CONSTRAINT re_review_valid_resolution CHECK (resolution IS NULL OR resolution IN ('renewed', 'expired', 'corrected', 'dismissed'))
);

CREATE INDEX idx_re_review_due ON re_review_queue(due_at) WHERE completed_at IS NULL;
CREATE INDEX idx_re_review_target ON re_review_queue(target_table, target_id);

COMMENT ON TABLE re_review_queue IS 'Tracks items requiring re-review due to TTL, source corrections, or decision changes';

-- ============================================================================
-- 5. Function to trigger re-review when source is corrected
-- ============================================================================

CREATE OR REPLACE FUNCTION trigger_source_correction_review()
RETURNS TRIGGER AS $$
BEGIN
    -- When a source record is updated, mark dependent assertions for re-verification
    UPDATE assertion
    SET requires_re_verification = TRUE,
        source_corrected_at = NOW()
    WHERE source_refs::text LIKE '%' || NEW.id::text || '%';
    
    -- Queue re-review for affected assertions
    INSERT INTO re_review_queue (target_table, target_id, trigger_type, trigger_ref, due_at)
    SELECT 'assertion', a.id, 'source_correction', NEW.id::text, NOW() + INTERVAL '24 hours'
    FROM assertion a
    WHERE a.source_refs::text LIKE '%' || NEW.id::text || '%'
      AND NOT EXISTS (
          SELECT 1 FROM re_review_queue r 
          WHERE r.target_table = 'assertion' 
            AND r.target_id = a.id 
            AND r.completed_at IS NULL
      );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER source_record_correction_trigger
AFTER UPDATE ON source_record
FOR EACH ROW
WHEN (OLD.payload IS DISTINCT FROM NEW.payload)
EXECUTE FUNCTION trigger_source_correction_review();

-- ============================================================================
-- 6. Function to auto-queue TTL expiry re-reviews
-- ============================================================================

CREATE OR REPLACE FUNCTION queue_ttl_expiry_reviews()
RETURNS void AS $$
BEGIN
    -- Queue re-review for decisions approaching TTL
    INSERT INTO re_review_queue (target_table, target_id, trigger_type, due_at)
    SELECT 'decision_event', d.id, 'ttl_expiry', 
           d.effective_from + (d.ttl_days || ' days')::interval
    FROM decision_event d
    WHERE d.ttl_days IS NOT NULL
      AND d.auto_expire = TRUE
      AND d.superseded_by IS NULL
      AND d.effective_from + (d.ttl_days || ' days')::interval <= NOW() + INTERVAL '7 days'
      AND NOT EXISTS (
          SELECT 1 FROM re_review_queue r 
          WHERE r.target_table = 'decision_event' 
            AND r.target_id = d.id 
            AND r.trigger_type = 'ttl_expiry'
            AND r.completed_at IS NULL
      );
    
    -- Queue re-review for interpretations approaching expiry
    INSERT INTO re_review_queue (target_table, target_id, trigger_type, due_at)
    SELECT 'interpretation', i.id, 'ttl_expiry', i.expires_at
    FROM interpretation i
    WHERE i.expires_at IS NOT NULL
      AND i.expires_at <= NOW() + INTERVAL '7 days'
      AND i.convergence_status NOT IN ('accepted', 'rejected')
      AND NOT EXISTS (
          SELECT 1 FROM re_review_queue r 
          WHERE r.target_table = 'interpretation' 
            AND r.target_id = i.id 
            AND r.trigger_type = 'ttl_expiry'
            AND r.completed_at IS NULL
      );
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- 7. View for pending re-reviews
-- ============================================================================

CREATE OR REPLACE VIEW pending_re_reviews AS
SELECT 
    r.id,
    r.target_table,
    r.target_id,
    r.trigger_type,
    r.trigger_ref,
    r.created_at,
    r.due_at,
    r.assigned_to,
    CASE 
        WHEN r.due_at < NOW() THEN 'overdue'
        WHEN r.due_at < NOW() + INTERVAL '24 hours' THEN 'urgent'
        ELSE 'upcoming'
    END as urgency,
    -- Include summary from target
    CASE r.target_table
        WHEN 'assertion' THEN (SELECT LEFT(statement, 100) FROM assertion WHERE id = r.target_id)
        WHEN 'interpretation' THEN (SELECT LEFT(statement, 100) FROM interpretation WHERE id = r.target_id)
        WHEN 'decision_event' THEN (SELECT LEFT(decision_statement, 100) FROM decision_event WHERE id = r.target_id)
    END as target_summary
FROM re_review_queue r
WHERE r.completed_at IS NULL
ORDER BY r.due_at;

-- ============================================================================
-- 8. Record schema version
-- ============================================================================

INSERT INTO ontology_schema_version (version, description)
VALUES ('1.1', 'Added TTL support, re-review tracking, and convergence workflow');

COMMIT;

\echo 'Migration 1.0 → 1.1 completed successfully'
