# PostgreSQL 제조 레퍼런스 구현

[English](README.en.md)

이 디렉터리는 `제품–창고–주문–재고 이벤트` 도메인과 40분 설비 정지 시나리오를 PostgreSQL로 구현한 **가상 예제**입니다. 모든 데이터와 ID는 가상이며 실제 시스템에 연결하지 않습니다.

## 구조

| 파일 | 설명 |
| --- | --- |
| `001_schema.sql` | 테이블 DDL, CHECK 제약, RLS 정책 |
| `002_seed_data.sql` | 가상 시드 데이터 |
| `003_verification_queries.sql` | 검증 및 데모 쿼리 |
| `004_migration_up.sql` | 스키마 버전 1.0 → 1.1 마이그레이션 |
| `005_migration_down.sql` | 스키마 버전 1.1 → 1.0 롤백 |

## 테이블 역할

`prompts/postgresql-setup.md`에서 정의한 역할을 따릅니다:

- **`source_record`**: L1 원천 기록 (센서 로그, ERP 이벤트 등)
- **`entity`**: L2 공통 객체 (제품, 창고, 주문, 설비)
- **`entity_link`**: 원천 ID ↔ 정규 L2 엔티티 ID 매핑
- **`assertion`**: 주장 기록 (5종 information_type × 4종 verification_status)
- **`interpretation`**: 부서/AI 해석 (공유 사실 덮어쓰기 금지)
- **`decision_event`**: 공식 결정 기록
- **`execution_event`**: 실행 결과 기록
- **`ontology_schema_version`**: 스키마 버전 추적

## 핵심 설계

### Bitemporal 추적

모든 테이블은 두 시간 축을 분리합니다:
- **`occurred_at`**: 사건이 실제 발생한 시각
- **`recorded_at`**: 시스템에 기록된 시각

이를 통해 늦게 도착한 데이터, 소급 정정, 감사 추적이 가능합니다.

### 5×4 독립 축 CHECK 제약

`information_type`과 `verification_status`는 독립 축입니다:

```sql
CHECK (information_type IN ('observation', 'hypothesis', 'reviewed_assessment', 'official_decision', 'execution_result'))
CHECK (verification_status IN ('unverified', 'in_review', 'verified', 'disputed'))
```

20개 조합 모두 허용됩니다. `verified` 상태는 `verification_evidence`가 필수입니다.

### Cross-System Entity Resolution

`entity_link` 테이블이 여러 원천 시스템의 ID를 정규 L2 엔티티 ID로 매핑합니다:

```sql
-- ERP의 'PRD-001'과 WMS의 'ITEM-001'이 같은 제품 'product-001'임을 기록
INSERT INTO entity_link (source_system, source_id, entity_id, entity_type)
VALUES ('erp', 'PRD-001', 'product-001', 'product'),
       ('wms', 'ITEM-001', 'product-001', 'product');
```

## 실행 방법

### 사전 요구사항

- PostgreSQL 14 이상
- psql 클라이언트

### 설치 및 실행

```bash
# 데이터베이스 생성
createdb manufacturing_demo

# 스키마 생성
psql -d manufacturing_demo -f 001_schema.sql

# 시드 데이터 삽입
psql -d manufacturing_demo -f 002_seed_data.sql

# 검증 쿼리 실행
psql -d manufacturing_demo -f 003_verification_queries.sql
```

### Docker 사용 시

```bash
docker run --name pg-demo -e POSTGRES_PASSWORD=demo -d postgres:14
docker exec -i pg-demo psql -U postgres -c "CREATE DATABASE manufacturing_demo;"
docker exec -i pg-demo psql -U postgres -d manufacturing_demo < 001_schema.sql
docker exec -i pg-demo psql -U postgres -d manufacturing_demo < 002_seed_data.sql
docker exec -i pg-demo psql -U postgres -d manufacturing_demo < 003_verification_queries.sql
```

## 검증

`003_verification_queries.sql`은 다음을 확인합니다:

1. 5×4 독립 조합 검증
2. Bitemporal 쿼리 예제
3. Entity Resolution 조회
4. 해석과 결정의 분리 확인
5. RLS 정책 동작 확인

## 마이그레이션

스키마 변경 시 버전 관리:

```bash
# 1.0 → 1.1 업그레이드
psql -d manufacturing_demo -f 004_migration_up.sql

# 1.1 → 1.0 롤백
psql -d manufacturing_demo -f 005_migration_down.sql
```

## 보안

- **RLS 정책**: L1 원천 데이터는 역할 기반 접근 제어
- **민감 컬럼 마스킹**: 개인정보가 포함될 수 있는 컬럼은 뷰로 마스킹
- **감사 로그**: 모든 변경은 `audit_log` 테이블에 기록

자세한 내용은 [보안/ACL 문서](../../docs/security-acl-action-contract.md)를 참조하세요.

## 한계

- 이 예제는 단일 PostgreSQL 인스턴스 기준입니다
- 실제 CDC/ETL 연동은 별도 구현이 필요합니다
- 고가용성, 샤딩, 복제는 범위 밖입니다
- 가상 데이터이므로 실제 업무 의미 검증은 별도 필요합니다
