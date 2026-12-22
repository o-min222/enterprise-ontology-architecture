-- ============================================================================
-- PostgreSQL 제조 레퍼런스 구현: 가상 시드 데이터
-- PostgreSQL Manufacturing Reference Implementation: Synthetic Seed Data
--
-- All data is SYNTHETIC. Event date: 2026-01-10, timezone: UTC.
-- Based on the 40-minute equipment outage scenario and Product-Warehouse-Order-Inventory domain.
-- ============================================================================

-- ============================================================================
-- L2 CONCEPT DEFINITIONS
-- ============================================================================

-- "가용 재고" (Available Inventory) definition - v1
INSERT INTO concept_definition (id, term, term_en, synonyms, definition_text, calculation_formula, sql_expression, source_columns, version, status, certified_by, certified_at, certification_notes) VALUES
('available_inventory_v1', '가용 재고', 'Available Inventory',
 ARRAY['가용재고', 'available stock', '판매 가능 재고'],
 '특정 시점에 판매 또는 출고 가능한 재고 수량. 실물 재고에서 이미 예약된 수량을 차감한 값.',
 '가용 재고 = 실물 재고 - 예약 수량',
 'SELECT physical_quantity - reserved_quantity AS available_inventory FROM inventory WHERE product_id = $1 AND warehouse_id = $2',
 '[{"table": "inventory", "column": "physical_quantity"}, {"table": "inventory", "column": "reserved_quantity"}]'::jsonb,
 '1', 'published', 'inventory_manager', '2025-06-01 09:00:00+00',
 'Approved by inventory steering committee. Standard definition aligned with ERP system.');

-- "가용 재고" definition - v2 (includes quality hold)
INSERT INTO concept_definition (id, term, term_en, synonyms, definition_text, calculation_formula, sql_expression, source_columns, version, status, certified_by, certified_at, certification_notes, supersedes) VALUES
('available_inventory_v2', '가용 재고', 'Available Inventory',
 ARRAY['가용재고', 'available stock', '판매 가능 재고'],
 '특정 시점에 판매 또는 출고 가능한 재고 수량. 실물 재고에서 예약 수량과 품질 검사 대기 수량을 차감한 값.',
 '가용 재고 = 실물 재고 - 예약 수량 - 품질 검사 대기 수량',
 'SELECT physical_quantity - reserved_quantity - quality_hold_quantity AS available_inventory FROM inventory WHERE product_id = $1 AND warehouse_id = $2',
 '[{"table": "inventory", "column": "physical_quantity"}, {"table": "inventory", "column": "reserved_quantity"}, {"table": "inventory", "column": "quality_hold_quantity"}]'::jsonb,
 '2', 'draft', NULL, NULL,
 NULL, 'available_inventory_v1');

-- "출고 완료" (Shipment Complete) definition
INSERT INTO concept_definition (id, term, term_en, synonyms, definition_text, calculation_formula, sql_expression, source_columns, version, status, certified_by, certified_at, certification_notes) VALUES
('shipment_complete_v1', '출고 완료', 'Shipment Complete',
 ARRAY['출고완료', 'shipped', '배송 시작'],
 '물류 창고에서 운송업체에 인계 완료된 상태. 운송장 번호가 발급되고 물리적 인수인계가 완료된 시점.',
 '출고 완료 = 운송장 발급 AND 창고 출고 스캔 완료',
 'SELECT CASE WHEN tracking_number IS NOT NULL AND warehouse_scan_out_at IS NOT NULL THEN TRUE ELSE FALSE END FROM shipment WHERE order_id = $1',
 '[{"table": "shipment", "column": "tracking_number"}, {"table": "shipment", "column": "warehouse_scan_out_at"}]'::jsonb,
 '1', 'published', 'logistics_manager', '2025-06-15 10:00:00+00',
 'Aligned with carrier integration requirements. Requires both tracking and physical scan.');

-- "설비 정지 시간" (Equipment Downtime) definition
INSERT INTO concept_definition (id, term, term_en, synonyms, definition_text, calculation_formula, sql_expression, source_columns, version, status, certified_by, certified_at, certification_notes) VALUES
('recorded_downtime_v1', '설비 정지 시간', 'Recorded Downtime',
 ARRAY['다운타임', 'downtime', '정지시간'],
 '센서 로그 기준 설비가 정지 상태였던 시간(분). 정지 이벤트와 재가동 이벤트 사이의 시간 차이.',
 '설비 정지 시간(분) = 재가동 시각 - 정지 시각',
 'SELECT EXTRACT(EPOCH FROM (restart_at - stop_at))/60 AS downtime_minutes FROM equipment_events WHERE equipment_id = $1 AND event_date = $2',
 '[{"table": "equipment_events", "column": "stop_at"}, {"table": "equipment_events", "column": "restart_at"}]'::jsonb,
 '1', 'published', 'mes_admin', '2025-07-01 08:00:00+00',
 'Based on sensor log timestamps. Does not include planned maintenance.');

-- Update v1 to reference v2
UPDATE concept_definition SET superseded_by = 'available_inventory_v2' WHERE id = 'available_inventory_v1';

-- ============================================================================
-- L2 ENTITIES
-- ============================================================================

-- Products (제품)
INSERT INTO entity (id, entity_type, name, description, attributes) VALUES
('product-001', 'product', 'Assembly Unit A', 'Primary assembly unit for production line 1',
 '{"sku": "ASM-A-001", "category": "assembly", "unit": "piece"}'),
('product-002', 'product', 'Component B', 'Sub-component for Assembly Unit A',
 '{"sku": "CMP-B-001", "category": "component", "unit": "piece"}'),
('product-003', 'product', 'Raw Material C', 'Raw material for Component B',
 '{"sku": "RAW-C-001", "category": "raw_material", "unit": "kg"}');

-- Warehouses (창고)
INSERT INTO entity (id, entity_type, name, description, attributes) VALUES
('warehouse-001', 'warehouse', 'Main Production Warehouse', 'Primary warehouse for production line 1',
 '{"location": "Building A", "capacity_sqm": 5000, "type": "production"}'),
('warehouse-002', 'warehouse', 'Raw Material Storage', 'Storage for raw materials',
 '{"location": "Building B", "capacity_sqm": 3000, "type": "storage"}');

-- Equipment (설비)
INSERT INTO entity (id, entity_type, name, description, attributes) VALUES
('equipment-001', 'equipment', 'MACHINE-DEMO', 'Primary production equipment for line 1',
 '{"line": "1", "manufacturer": "Demo Corp", "model": "DM-1000", "installed": "2024-01-15"}'),
('equipment-002', 'equipment', 'Cooling System A', 'Cooling system for MACHINE-DEMO',
 '{"type": "cooling", "capacity_kw": 50, "linked_equipment": "equipment-001"}');

-- Orders (주문)
INSERT INTO entity (id, entity_type, name, description, attributes) VALUES
('order-001', 'order', 'ORD-2026-0110-001', 'Customer order due 2026-01-10',
 '{"customer": "Customer X", "due_date": "2026-01-10", "priority": "high"}'),
('order-002', 'order', 'ORD-2026-0111-001', 'Customer order due 2026-01-11',
 '{"customer": "Customer Y", "due_date": "2026-01-11", "priority": "normal"}');

-- Inventory (재고)
INSERT INTO entity (id, entity_type, name, description, attributes) VALUES
('inventory-001', 'inventory', 'Product-001 at Warehouse-001', 'Assembly Unit A inventory at main warehouse',
 '{"product_id": "product-001", "warehouse_id": "warehouse-001"}'),
('inventory-002', 'inventory', 'Product-002 at Warehouse-001', 'Component B inventory at main warehouse',
 '{"product_id": "product-002", "warehouse_id": "warehouse-001"}');

-- ============================================================================
-- ENTITY LINKS (Cross-System Resolution)
-- ============================================================================

-- ERP system mappings
INSERT INTO entity_link (source_system, source_id, entity_id, entity_type, confidence, link_method) VALUES
('erp', 'PRD-001', 'product-001', 'product', 1.0, 'manual'),
('erp', 'PRD-002', 'product-002', 'product', 1.0, 'manual'),
('erp', 'PRD-003', 'product-003', 'product', 1.0, 'manual'),
('erp', 'WH-MAIN', 'warehouse-001', 'warehouse', 1.0, 'manual'),
('erp', 'WH-RAW', 'warehouse-002', 'warehouse', 1.0, 'manual'),
('erp', 'SO-20260110-001', 'order-001', 'order', 1.0, 'manual'),
('erp', 'SO-20260111-001', 'order-002', 'order', 1.0, 'manual');

-- WMS (Warehouse Management System) mappings
INSERT INTO entity_link (source_system, source_id, entity_id, entity_type, confidence, link_method) VALUES
('wms', 'ITEM-001', 'product-001', 'product', 0.95, 'fuzzy_match'),
('wms', 'ITEM-002', 'product-002', 'product', 0.95, 'fuzzy_match'),
('wms', 'LOC-A-001', 'warehouse-001', 'warehouse', 1.0, 'manual'),
('wms', 'LOC-B-001', 'warehouse-002', 'warehouse', 1.0, 'manual');

-- MES (Manufacturing Execution System) mappings
INSERT INTO entity_link (source_system, source_id, entity_id, entity_type, confidence, link_method) VALUES
('mes', 'EQUIP-DM1000-01', 'equipment-001', 'equipment', 1.0, 'manual'),
('mes', 'EQUIP-COOL-A', 'equipment-002', 'equipment', 1.0, 'manual');

-- Sensor system mappings
INSERT INTO entity_link (source_system, source_id, entity_id, entity_type, confidence, link_method) VALUES
('sensor', 'MACHINE-DEMO', 'equipment-001', 'equipment', 1.0, 'rule_based'),
('sensor', 'COOL-SYS-A', 'equipment-002', 'equipment', 1.0, 'rule_based');

-- ============================================================================
-- L1 SOURCE RECORDS (40-minute outage scenario)
-- ============================================================================

-- Sensor log: 40-minute outage (L1-LOG-1 from synthetic-sources.md)
INSERT INTO source_record (source_system, source_id, record_type, payload, occurred_at, recorded_at, collector, collection_method, completeness, known_issues) VALUES
('sensor', 'LOG-2026-0110-001', 'sensor_log',
 '{"equipment_id": "MACHINE-DEMO", "event_type": "stop", "timestamp": "2026-01-10T09:00:00Z", "sensor_version": "v1"}',
 '2026-01-10 09:00:00+00', '2026-01-10 09:00:05+00', 'sensor_collector_v1', 'api', 1.0, NULL),

('sensor', 'LOG-2026-0110-002', 'sensor_log',
 '{"equipment_id": "MACHINE-DEMO", "event_type": "restart", "timestamp": "2026-01-10T09:40:00Z", "sensor_version": "v1"}',
 '2026-01-10 09:40:00+00', '2026-01-10 09:40:05+00', 'sensor_collector_v1', 'api', 1.0, NULL);

-- Sensor collector was offline 08:30-08:50 (gap in collection)
INSERT INTO source_record (source_system, source_id, record_type, payload, occurred_at, recorded_at, collector, collection_method, completeness, known_issues) VALUES
('sensor', 'LOG-2026-0110-GAP', 'collection_gap',
 '{"gap_start": "2026-01-10T08:30:00Z", "gap_end": "2026-01-10T08:50:00Z", "reason": "collector_offline"}',
 NULL, '2026-01-10 10:00:00+00', 'sensor_collector_v1', 'manual', NULL,
 ARRAY['Data collection gap 08:30-08:50 UTC, events during this period may be missing']);

-- Wiki summary (L1-WIKI-1 - note: this is a secondary source, not authoritative)
INSERT INTO source_record (source_system, source_id, record_type, payload, occurred_at, recorded_at, collector, collection_method, completeness, known_issues) VALUES
('wiki', 'WIKI-2026-0110-001', 'wiki_entry',
 '{"title": "Equipment MACHINE-DEMO Outage 2026-01-10", "content": "Downtime was 20 minutes. Cooling system was the cause.", "version": "v2", "no_source_link": true}',
 NULL, '2026-01-10 12:00:00+00', 'wiki_author_unknown', 'manual', NULL,
 ARRAY['No original source link provided', 'Downtime duration conflicts with sensor log (20 vs 40 min)', 'Cause assertion lacks evidence']);

-- ERP inventory event
INSERT INTO source_record (source_system, source_id, record_type, payload, occurred_at, recorded_at, collector, collection_method, completeness, known_issues) VALUES
('erp', 'INV-EVT-2026-0110-001', 'inventory_event',
 '{"product_id": "PRD-001", "warehouse_id": "WH-MAIN", "event_type": "adjustment", "quantity_change": -50, "reason": "production_delay", "related_equipment": "MACHINE-DEMO"}',
 '2026-01-10 11:00:00+00', '2026-01-10 11:00:30+00', 'erp_integration', 'api', 1.0, NULL);

-- ============================================================================
-- ASSERTIONS (demonstrating 5×4 combinations)
-- ============================================================================

-- observation/unverified: Raw sensor reading
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, semantic_context, occurred_at) VALUES
('assert-001', ARRAY['equipment-001'],
 'Sensor log records MACHINE-DEMO stopped at 09:00 and restarted at 09:40 on 2026-01-10.',
 'observation', 'unverified',
 'sensor_collector_v1',
 '[{"source_id": "L1-LOG-1", "locator": "source_record/LOG-2026-0110-001", "source_version": "v1", "accessed_at": "2026-01-10T10:00:00Z", "availability": "available"}]',
 '{"model_id": "L2-MODEL-1", "model_version": "v1", "definition": "recorded_downtime_minutes is the difference between stop and restart sensor records"}',
 '2026-01-10 09:00:00+00');

-- observation/verified: Confirmed by multiple sources
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, verification_evidence, verification_scope, verification_method, occurred_at) VALUES
('assert-002', ARRAY['equipment-001'],
 'MACHINE-DEMO was stopped for 40 minutes (09:00-09:40) on 2026-01-10 per sensor records.',
 'observation', 'verified',
 'data_analyst_01',
 '[{"source_id": "L1-LOG-1", "locator": "source_record/LOG-2026-0110-001", "source_version": "v1", "accessed_at": "2026-01-10T10:30:00Z", "availability": "available"}]',
 '{"evidence_refs": ["source_record/LOG-2026-0110-001", "source_record/LOG-2026-0110-002"], "checked_by": "data_analyst_01", "checked_at": "2026-01-10T10:30:00Z"}',
 'Sensor log start/stop timestamps',
 'Direct sensor record comparison',
 '2026-01-10 09:00:00+00');

-- hypothesis/unverified: Cooling system cause hypothesis
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-003', ARRAY['equipment-001', 'equipment-002'],
 'The cooling system may have caused the equipment stoppage (hypothesis based on wiki entry, not confirmed).',
 'hypothesis', 'unverified',
 'analyst_model_v1',
 '[{"source_id": "L1-WIKI-1", "locator": "source_record/WIKI-2026-0110-001", "source_version": "v2", "accessed_at": "2026-01-10T13:00:00Z", "availability": "available"}]',
 '2026-01-10 09:00:00+00');

-- hypothesis/disputed: Duration hypothesis
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-004', ARRAY['equipment-001'],
 'The outage lasted 20 minutes (per wiki, disputed by sensor data showing 40 minutes).',
 'hypothesis', 'disputed',
 'wiki_aggregator',
 '[{"source_id": "L1-WIKI-1", "locator": "source_record/WIKI-2026-0110-001", "source_version": "v2", "accessed_at": "2026-01-10T13:00:00Z", "availability": "available"}]',
 '2026-01-10 09:00:00+00');

-- reviewed_assessment/unverified: Delivery risk assessment
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, semantic_context, occurred_at) VALUES
('assert-005', ARRAY['order-001', 'equipment-001'],
 'The 40-minute outage increases delivery risk for ORD-2026-0110-001 (same-day due date).',
 'reviewed_assessment', 'unverified',
 'production_dept',
 '[{"source_id": "ASSESSMENT-PRODUCTION-1", "locator": "interpretations/production", "source_version": "v1", "accessed_at": "2026-01-10T11:00:00Z", "availability": "available"}]',
 '{"model_id": "risk-model-v1", "model_version": "v1", "definition": "Delivery risk based on remaining production time vs due date"}',
 '2026-01-10 09:40:00+00');

-- reviewed_assessment/verified: Confirmed impact
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, verification_evidence, verification_scope, verification_method, occurred_at) VALUES
('assert-006', ARRAY['inventory-001', 'equipment-001'],
 'Inventory adjustment of -50 units for product-001 was recorded due to production delay.',
 'reviewed_assessment', 'verified',
 'inventory_manager',
 '[{"source_id": "ERP-INV-001", "locator": "source_record/INV-EVT-2026-0110-001", "source_version": null, "accessed_at": "2026-01-10T12:00:00Z", "availability": "available"}]',
 '{"evidence_refs": ["source_record/INV-EVT-2026-0110-001"], "checked_by": "inventory_manager", "checked_at": "2026-01-10T12:00:00Z"}',
 'ERP inventory adjustment record',
 'ERP transaction log review',
 '2026-01-10 11:00:00+00');

-- official_decision/unverified: Restart decision (not yet confirmed current)
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-007', ARRAY['equipment-001'],
 'Operations committee decided to restart MACHINE-DEMO at 10:00.',
 'official_decision', 'unverified',
 'committee_secretary',
 '[{"source_id": "DECISION-1", "locator": "decisions/restart-001", "source_version": "v1", "accessed_at": "2026-01-10T10:05:00Z", "availability": "available"}]',
 '2026-01-10 10:00:00+00');

-- official_decision/disputed: Conflicting decisions
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-008', ARRAY['equipment-001'],
 'Restart decision is on hold pending additional review (conflicts with earlier restart decision).',
 'official_decision', 'disputed',
 'committee_secretary',
 '[{"source_id": "DECISION-2", "locator": "decisions/hold-001", "source_version": "v2", "accessed_at": "2026-01-10T10:10:00Z", "availability": "available"}]',
 '2026-01-10 10:05:00+00');

-- execution_result/unverified: Timeout case
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-009', ARRAY['equipment-001'],
 'Work order creation request T-DEMO-1 sent to test system but timed out; actual creation status unknown.',
 'execution_result', 'unverified',
 'automation_agent_v1',
 '[{"source_id": "EXECUTION-1", "locator": "execution_events/T-DEMO-1", "source_version": "v1", "accessed_at": "2026-01-10T10:15:00Z", "availability": "available"}]',
 '2026-01-10 10:10:00+00');

-- execution_result/verified: Confirmed execution
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, verification_evidence, verification_scope, verification_method, occurred_at) VALUES
('assert-010', ARRAY['inventory-001'],
 'Inventory count adjustment completed successfully in ERP system.',
 'execution_result', 'verified',
 'erp_integration',
 '[{"source_id": "ERP-TXN-001", "locator": "source_record/INV-EVT-2026-0110-001", "source_version": null, "accessed_at": "2026-01-10T11:30:00Z", "availability": "available"}]',
 '{"evidence_refs": ["source_record/INV-EVT-2026-0110-001"], "checked_by": "erp_integration", "checked_at": "2026-01-10T11:30:00Z", "transaction_id": "TXN-20260110-001"}',
 'ERP transaction confirmation',
 'Transaction log and inventory query',
 '2026-01-10 11:00:00+00');

-- ============================================================================
-- INTERPRETATIONS (Department assessments)
-- ============================================================================

-- Production team: Delivery risk (ASSESSMENT-PRODUCTION-1)
INSERT INTO interpretation (id, entity_ids, statement, purpose, criteria, information_type, verification_status, author_department, author_or_model, source_refs, assessed_at) VALUES
('interp-001', ARRAY['order-001', 'equipment-001'],
 'The 40-minute outage creates high delivery risk for same-day orders.',
 'delivery_risk',
 'Same-day delivery commitment. 40 minutes of lost production time.',
 'reviewed_assessment', 'unverified',
 'production', 'production_manager_01',
 '[{"source_id": "L1-LOG-1", "locator": "source_record/LOG-2026-0110-001", "source_version": "v1", "accessed_at": "2026-01-10T10:30:00Z", "availability": "available"}]',
 '2026-01-10 10:30:00+00');

-- Maintenance team: Recurrence risk (ASSESSMENT-MAINTENANCE-1)
INSERT INTO interpretation (id, entity_ids, statement, purpose, criteria, information_type, verification_status, author_department, author_or_model, source_refs, assessed_at) VALUES
('interp-002', ARRAY['equipment-001'],
 'Cannot determine high recurrence risk from a single outage event without 30-day history.',
 'recurrence_risk',
 '30-day recurrence history required. History access not available.',
 'reviewed_assessment', 'unverified',
 'maintenance', 'maintenance_engineer_01',
 '[{"source_id": "L1-LOG-1", "locator": "source_record/LOG-2026-0110-001", "source_version": "v1", "accessed_at": "2026-01-10T10:45:00Z", "availability": "available"}]',
 '2026-01-10 10:45:00+00');

-- AI model interpretation
INSERT INTO interpretation (id, entity_ids, statement, purpose, criteria, information_type, verification_status, author_department, author_or_model, source_refs, assessed_at) VALUES
('interp-003', ARRAY['equipment-001', 'equipment-002'],
 'Cooling system correlation with outage requires further investigation. Wiki assertion lacks source evidence.',
 'root_cause_analysis',
 'Correlation analysis requires sensor data, maintenance logs, and cooling system telemetry.',
 'hypothesis', 'in_review',
 'analytics', 'analyst_model_v1',
 '[{"source_id": "L1-WIKI-1", "locator": "source_record/WIKI-2026-0110-001", "source_version": "v2", "accessed_at": "2026-01-10T13:00:00Z", "availability": "available"}]',
 '2026-01-10 13:00:00+00');

-- ============================================================================
-- DECISION EVENTS
-- ============================================================================

-- Initial restart decision (DECISION-1)
INSERT INTO decision_event (id, entity_ids, decision_type, decision_statement, rationale, authority, authority_level, verification_status, effective_from, decided_at, supporting_refs) VALUES
('decision-001', ARRAY['equipment-001'],
 'restart',
 'Approve restart of MACHINE-DEMO.',
 'Visual inspection completed. No visible damage.',
 'Operations Committee',
 'committee',
 'verified',
 '2026-01-10 10:00:00+00',
 '2026-01-10 10:00:00+00',
 '[{"ref_type": "meeting_minutes", "ref_id": "MTG-2026-0110-001"}]');

-- Hold decision superseding restart (DECISION-2)
INSERT INTO decision_event (id, entity_ids, decision_type, decision_statement, rationale, authority, authority_level, verification_status, effective_from, supersedes, decided_at, withdrawal_conditions, supporting_refs) VALUES
('decision-002', ARRAY['equipment-001'],
 'hold',
 'Hold restart pending additional cooling system review.',
 'Cooling system telemetry shows anomaly. Requires engineering review.',
 'Operations Committee',
 'committee',
 'unverified',
 '2026-01-10 10:05:00+00',
 'decision-001',
 '2026-01-10 10:05:00+00',
 'Complete cooling system inspection by maintenance engineering.',
 '[{"ref_type": "telemetry_alert", "ref_id": "ALERT-COOL-001"}]');

-- Update superseded_by on decision-001
UPDATE decision_event SET superseded_by = 'decision-002' WHERE id = 'decision-001';

-- ============================================================================
-- EXECUTION EVENTS
-- ============================================================================

-- Work order creation attempt (timeout - EXECUTION-1)
INSERT INTO execution_event (id, entity_ids, action_type, action_description, target_system, target_endpoint, request_payload, idempotency_key, execution_status, verification_status, requested_at, executor, decision_ref) VALUES
('exec-001', ARRAY['equipment-001'],
 'create_work_order',
 'Create inspection work order for MACHINE-DEMO following outage.',
 'work_order_system',
 '/api/work-orders',
 '{"equipment_id": "MACHINE-DEMO", "type": "inspection", "priority": "high", "description": "Post-outage inspection"}',
 'WO-2026-0110-001',
 'timeout',
 'unverified',
 '2026-01-10 10:10:00+00',
 'automation_agent_v1',
 'decision-001');

-- Inventory adjustment (successful)
INSERT INTO execution_event (id, entity_ids, action_type, action_description, target_system, target_endpoint, request_payload, response_payload, idempotency_key, execution_status, verification_status, requested_at, executed_at, completed_at, executor) VALUES
('exec-002', ARRAY['inventory-001'],
 'adjust_inventory',
 'Adjust inventory for production delay.',
 'erp',
 '/api/inventory/adjustments',
 '{"product_id": "PRD-001", "warehouse_id": "WH-MAIN", "adjustment": -50, "reason": "production_delay"}',
 '{"transaction_id": "TXN-20260110-001", "status": "completed", "new_quantity": 450}',
 'INV-ADJ-2026-0110-001',
 'success',
 'verified',
 '2026-01-10 11:00:00+00',
 '2026-01-10 11:00:15+00',
 '2026-01-10 11:00:30+00',
 'erp_integration');

-- ============================================================================
-- Additional 5×4 combination examples
-- ============================================================================

-- observation/in_review
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-011', ARRAY['equipment-002'],
 'Cooling system temperature reading showed 85°C at 08:55 (under review for sensor accuracy).',
 'observation', 'in_review',
 'sensor_collector_v1',
 '[{"source_id": "SENSOR-COOL-001", "locator": "sensor_logs/cooling", "source_version": "v1", "accessed_at": "2026-01-10T10:00:00Z", "availability": "available"}]',
 '2026-01-10 08:55:00+00');

-- hypothesis/in_review
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-012', ARRAY['equipment-001', 'equipment-002'],
 'Elevated cooling temperature may have triggered automatic shutdown (hypothesis under investigation).',
 'hypothesis', 'in_review',
 'maintenance_engineer_01',
 '[{"source_id": "SENSOR-COOL-001", "locator": "sensor_logs/cooling", "source_version": "v1", "accessed_at": "2026-01-10T11:00:00Z", "availability": "available"}]',
 '2026-01-10 08:55:00+00');

-- hypothesis/verified
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, verification_evidence, verification_scope, verification_method, occurred_at) VALUES
('assert-013', ARRAY['equipment-001'],
 'Production loss hypothesis: 40-minute outage resulted in approximately 50 fewer units produced.',
 'hypothesis', 'verified',
 'production_analyst',
 '[{"source_id": "PROD-RATE-001", "locator": "production_metrics/line1", "source_version": "v1", "accessed_at": "2026-01-10T12:00:00Z", "availability": "available"}]',
 '{"evidence_refs": ["production_metrics/line1", "source_record/INV-EVT-2026-0110-001"], "checked_by": "production_analyst", "checked_at": "2026-01-10T12:00:00Z"}',
 'Production rate calculation vs inventory adjustment',
 'Standard production rate (75 units/hour) × 40 minutes ≈ 50 units',
 '2026-01-10 09:40:00+00');

-- reviewed_assessment/in_review
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-014', ARRAY['order-001'],
 'Order ORD-2026-0110-001 may require expedited shipping (assessment pending logistics review).',
 'reviewed_assessment', 'in_review',
 'logistics_coordinator',
 '[{"source_id": "ORDER-001", "locator": "orders/ORD-2026-0110-001", "source_version": "v1", "accessed_at": "2026-01-10T11:30:00Z", "availability": "available"}]',
 '2026-01-10 11:30:00+00');

-- reviewed_assessment/disputed
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-015', ARRAY['equipment-001'],
 'Equipment requires immediate replacement (disputed: maintenance recommends repair first).',
 'reviewed_assessment', 'disputed',
 'procurement_team',
 '[{"source_id": "MAINT-001", "locator": "maintenance_reports/equipment-001", "source_version": "v1", "accessed_at": "2026-01-10T14:00:00Z", "availability": "available"}]',
 '2026-01-10 14:00:00+00');

-- official_decision/in_review
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-016', ARRAY['order-002'],
 'Decision to prioritize ORD-2026-0111-001 is pending final approval.',
 'official_decision', 'in_review',
 'operations_manager',
 '[{"source_id": "PRIORITY-001", "locator": "decisions/priority-queue", "source_version": "v1", "accessed_at": "2026-01-10T15:00:00Z", "availability": "available"}]',
 '2026-01-10 15:00:00+00');

-- official_decision/verified
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, verification_evidence, verification_scope, verification_method, occurred_at) VALUES
('assert-017', ARRAY['equipment-001'],
 'Maintenance inspection approved and scheduled for 2026-01-11 08:00.',
 'official_decision', 'verified',
 'maintenance_manager',
 '[{"source_id": "SCHEDULE-001", "locator": "maintenance_schedule/equipment-001", "source_version": "v1", "accessed_at": "2026-01-10T16:00:00Z", "availability": "available"}]',
 '{"evidence_refs": ["maintenance_schedule/equipment-001", "approval_records/MAINT-APPR-001"], "checked_by": "maintenance_manager", "checked_at": "2026-01-10T16:00:00Z"}',
 'Maintenance schedule and approval records',
 'Schedule system entry and manager approval signature',
 '2026-01-10 16:00:00+00');

-- execution_result/in_review
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-018', ARRAY['equipment-001'],
 'Emergency notification sent to maintenance team (delivery confirmation pending).',
 'execution_result', 'in_review',
 'notification_service',
 '[{"source_id": "NOTIF-001", "locator": "notifications/NOTIF-2026-0110-001", "source_version": "v1", "accessed_at": "2026-01-10T09:05:00Z", "availability": "available"}]',
 '2026-01-10 09:02:00+00');

-- execution_result/disputed
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-019', ARRAY['equipment-001'],
 'Automated restart command executed (disputed: maintenance claims manual restart was performed).',
 'execution_result', 'disputed',
 'mes_integration',
 '[{"source_id": "MES-CMD-001", "locator": "mes_commands/restart-001", "source_version": "v1", "accessed_at": "2026-01-10T09:45:00Z", "availability": "available"}]',
 '2026-01-10 09:40:00+00');

-- observation/disputed
INSERT INTO assertion (id, entity_ids, statement, information_type, verification_status, author_or_model, source_refs, occurred_at) VALUES
('assert-020', ARRAY['equipment-001'],
 'Visual inspection showed no damage (disputed: technician later noted micro-fractures).',
 'observation', 'disputed',
 'shift_supervisor',
 '[{"source_id": "INSPECT-001", "locator": "inspection_reports/visual-001", "source_version": "v1", "accessed_at": "2026-01-10T10:15:00Z", "availability": "available"}]',
 '2026-01-10 10:00:00+00');
