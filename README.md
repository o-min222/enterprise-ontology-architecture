# Evidence-First

![Evidence-First — 출처, 의미, 독립적 해석](assets/banner.svg)

한국어 · [English](README.en.md) · [日本語](README.ja.md) · [中文](README.zh.md)

**근거를 확인하고, 해석을 구분하고, 권한 안에서 실행하는 AI 작업 방식.**
행동 지침만으로 시작하고, 필요할 때 Wiki·SQLite·그래프 DB·RAG를 추가하세요.

`0.1.1 preview` · 로컬 도우미 · 다국어 · 공식 디렉터리 미등록

### 빠른 설치

Codex CLI:

```sh
codex plugin marketplace add o-min222/enterprise-ontology-architecture
codex plugin add evidence-first@evidence-first-plugins
```

Claude Code 대화창:

```text
/plugin marketplace add o-min222/enterprise-ontology-architecture
/plugin install evidence-first@evidence-first-plugins
```

설치 후 새 대화에서 “Evidence-First를 설정해줘. 한국어로 설명하고 행동 지침만으로 시작해줘.”라고 요청하세요. Codex는 `$evidence-first-setup`, Claude Code는 `/evidence-first:evidence-first-setup`으로 직접 호출할 수 있습니다. 일반 작업은 설정 없이 핵심 스킬로 바로 시작할 수 있습니다.

그 밖의 AI는 `skills/evidence-first` 폴더 전체를 사용하세요. 자동 호출·프로젝트 지침 연결·업데이트·삭제는 [플러그인 안내](docs/plugin-guide.ko.md)에 설명했습니다. 플러그인 설치가 AGENTS.md나 CLAUDE.md를 대상 프로젝트에 자동 배포하지는 않습니다.

| 필요 | 제공 기능 |
| --- | --- |
| 분석·코딩 시 근거와 추론 구분 | 핵심 행동 지침, 5×4 독립 분류, 비례적 검증 |
| 프로젝트 지식 축적 | 선택적 Wiki·SQLite·실제 로컬 RDF DB |
| 출처를 붙인 검색 | 로컬 BM25 검색, AI가 답변 생성 |
| 환경 개선 | 실제 문제에 따른 제안·허용 범위 내 실행·결과 확인 |
| 언어 선택 | 영·한 상세 지침, 일·중 빠른 시작/메시지, 다른 언어 응답과 명시적 대체 |

[사용 예제](skills/evidence-first/examples/README.md) · [설치 상세](docs/evidence-first-installation.md) · [변경 이력](CHANGELOG.md) · [기여](CONTRIBUTING.md) · [지원/라이선스 상태](SUPPORT.md) · [개인정보](PRIVACY.md) · [보안](SECURITY.md)

[MIT 라이선스](LICENSE)로 배포합니다. 저작권·허가 고지를 보존해 사용·수정·재배포할 수 있습니다. 플러그인은 AI 호스트의 실제 접근 권한을 확대하지 않습니다.

---

## 저장소 구조: 두 계층

이 저장소는 두 가지 상호 보완적인 계층으로 구성됩니다:

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              이 저장소                                       │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│   ┌───────────────────────────────────────────────────────────────────┐    │
│   │  계층 A: 기업 온톨로지 레퍼런스 아키텍처 & 거버넌스                    │    │
│   │  Enterprise Ontology Reference Architecture & Governance          │    │
│   │                                                                   │    │
│   │  • docs/           아키텍처 원칙, 거버넌스, 구현 가이드             │    │
│   │  • prompts/        PostgreSQL, Wiki 구축 프롬프트                 │    │
│   │  • examples/       PostgreSQL 제조 레퍼런스 구현 (가상)            │    │
│   │                                                                   │    │
│   │  L1 원천 기록 ──────▶ L2 공통 모델 ──────▶ L3 활용 (AI 포함)       │    │
│   │  (source_record)      (entity)            (외부 소비자)            │    │
│   └───────────────────────────────────────────────────────────────────┘    │
│                                      │                                      │
│                                      ▼                                      │
│   ┌───────────────────────────────────────────────────────────────────┐    │
│   │  계층 B: Evidence-First AI 스킬 & 플러그인                         │    │
│   │  Evidence-First AI Skill & Plugin                                 │    │
│   │                                                                   │    │
│   │  • skills/evidence-first/    재사용 가능한 AI 행동 지침            │    │
│   │  • .claude-plugin/           Claude Code/Codex 플러그인 배포       │    │
│   │                                                                   │    │
│   │  근거 확인 ──▶ 해석 구분 ──▶ 비례적 검증 ──▶ 권한 내 실행          │    │
│   └───────────────────────────────────────────────────────────────────┘    │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

**계층 A**는 기업 데이터 아키텍처의 설계 원칙과 거버넌스를 제공합니다. AI 없이도 적용할 수 있는 독립적인 아키텍처입니다.

**계층 B**는 계층 A의 원칙을 AI 작업에 적용하는 재사용 가능한 행동 지침입니다. AI는 온톨로지의 필수 구성요소가 아니라 외부 L3 활용자입니다.

---

## 기업 온톨로지의 신뢰성과 활용성을 높이기 위한 설계 원칙

한국어 · [English](README.en.md) · [日本語](README.ja.md) · [中文](README.zh.md)

기업의 원천 기록(L1)과 공통 의미 모델(L2)을 공유 자산으로 관리하고, 개인·부서·AI의 해석을 독립적으로 보존하는 아키텍처 및 데이터 거버넌스 제언입니다.

## 핵심 원칙

- **공유:** 원천 데이터와 공통 의미 모델은 권한 범위 안에서 공유합니다.
- **독립:** 해석과 평가는 공통 사실을 덮어쓰지 않습니다.
- **비례:** 중요도와 위험에 따라 관리 수준을 조정합니다.
- **추적 가능성:** 출처, 수집 맥락, 정의와 변경 이력을 확인합니다.

## 구축 접근

기존 관계형 DB와 API로 작은 객체 모델부터 시작할 수 있습니다. 그래프 DB, Wiki, RAG, MCP는 각각의 역할과 필요성을 확인한 뒤 선택합니다. AI는 온톨로지 자체가 아니라 외부 활용 수단입니다.

> 공개 저장소입니다. 기업 내부 자료, 개인정보, 비밀정보는 게시하지 않습니다.

## Evidence-First: 여러 코딩 AI를 위한 스킬

공유 L1·L2 활용, 해석 독립, 비례적 검증, 출처 추적에 **실행 권한 분리**를 더한 재사용 가능한 행동 지침입니다. AI는 온톨로지의 외부 활용자이며, 스킬은 실제 접근 통제나 승인 시스템을 대체하지 않습니다.

- [한국어 스킬 본문](skills/evidence-first/SKILL.ko.md) · [표준 진입점](skills/evidence-first/SKILL.md): 같은 스킬의 공통 규칙.
- [설치 및 연동](docs/evidence-first-installation.md): Codex·Claude Code 설치, AGENTS.md·CLAUDE.md 연결, 버전 고정과 업데이트.
- [가상 예제](skills/evidence-first/examples/README.md): 원천 충돌·독립 평가·실행 결과 및 선택적 JSON 기록.
- [검증과 테스트 시나리오](tests/README.md): 구조·출처 연결·5×4 독립 조합 검사와 행동 평가.

`information_type` 5종과 `verification_status` 4종은 독립 축입니다. 공식 결정의 존재, 내용의 타당성, 현재 실행 권한을 구분합니다. 설치만으로 항상 적용되는 것은 아니므로, 기본 원칙을 프로젝트 지침에 연결하는 방법도 설치 안내에 포함했습니다.

기존 아키텍처 문서는 `docs/`, 구축 프롬프트는 `prompts/`에 보존되어 있습니다.

### 아키텍처 문서

- [데이터 거버넌스](docs/data-governance.md): 변경 경로 분리, 비례적 관리
- [결정 수렴 플레이북](docs/decision-convergence-playbook.md): 해석에서 공식 결정으로의 수렴 절차
- [자동 메타데이터 캡처](docs/automated-metadata-lineage.md): CDC/ETL/AI 기본값 패턴
- [보안/ACL 및 액션 계약](docs/security-acl-action-contract.md): RLS 정책, 4단계 실행 계약

### 레퍼런스 구현

- [PostgreSQL 제조 레퍼런스](examples/manufacturing-postgres/README.md): 40분 설비 정지 시나리오, DDL, 가상 데이터, 검증 쿼리

### 처음 선택하고 필요할 때 확장

초기 설정에서 **저장 방식**(없음·Wiki·관계형 DB·그래프 DB·조합)과 **활용 기능**(기본 조회·관계 탐색·RAG)을 별도로 선택할 수 있습니다. 공통 행동 원칙은 모든 구성에서 유지됩니다. 이후 저장소와 기능을 추가하거나 기준 저장소를 이전할 수 있습니다.

[설정 및 전환 절차](skills/evidence-first/references/workspace-lifecycle.md)에는 AI의 선택·설정·일상 운영·이전 규칙이 있습니다. 선택적 로컬 보조 도구는 파일 Wiki·SQLite·Oxigraph 그래프 DB를 생성하고 주장 레코드를 실제로 이전합니다. 이전은 읽기 전용 계획 → 복사·전체 값 대조 → 기준 전환으로 진행하며 원본을 남깁니다. 여러 저장소는 기준 하나를 정하고 자동 양방향 동기화를 가정하지 않습니다.

[그래프 DB·RAG 안내](skills/evidence-first/references/graph-and-rag.md)에는 선택 의존성 설치, 객체·출처·모델 관계 조회, 로컬 키워드 RAG 색인·검색·AI의 근거 기반 응답 절차가 있습니다. 그래프 DB는 실제 Oxigraph RDF DB이며 RAG는 Wiki·SQLite·그래프 DB 모두에서 사용할 수 있습니다. 기본 RAG는 로컬 FTS5/BM25 검색이며 원격 모델 API·임베딩 서비스·범용 GraphRAG 추론은 별도 연결 범위입니다.

### AI가 필요를 발견해 제안하고 진행

작업 중 반복 조회·관계 탐색의 어려움·검색 실패·오래된 색인처럼 구성을 재검토할 필요가 생기면 AI가 먼저 대안을 비교하고 변경을 제안합니다. 현재 방식 유지도 선택지입니다. 허용된 범위에서는 기존 도구로 실행·데이터 대조·효과 확인까지 이어가고, 효과가 없거나 전제가 달라지면 확장을 멈추고 복구·재검토합니다.

[환경 개선 절차](skills/evidence-first/references/adaptive-environment.md)는 기본적으로 현재 요청의 권한을 따르는 `task_scoped`로 동작합니다. 필요하면 프로젝트별로 제안만 하는 `propose_only` 또는 소유자가 지정한 로컬 변경을 자율 적용하는 `scoped_auto`를 기록할 수 있습니다. 정책은 AI가 읽는 지침이며 CLI·OS·서버의 권한 통제를 대신하지 않습니다.

[효율 비교와 학습](skills/evidence-first/references/efficient-work.md)은 현재 방법과 유망한 대안을 작은 범위에서 비교하고, 정확성·출처·권한을 유지하면서 시간·재작업·설정/유지 부담을 줄이는 방법을 찾게 합니다. 단발성 작업은 간단히 마치고, 재사용할 가치가 있는 관측 결과만 조건부 로컬 경험으로 남깁니다. 같은 조건에서는 경험을 활용하고 조건이 달라지면 재검토하며, 구성 확장 자체를 성과로 삼지 않습니다.

### 다국어 지원

AI는 사용자가 요청한 언어로 답하며, 영어 지침을 읽더라도 영어 답변을 강제하지 않습니다. 한국어·영어 핵심 문서와 일본어·중국어 빠른 시작을 제공하고, 생성 Wiki의 안내·RAG 생성 규칙은 `en`·`ko`·`ja`·`zh` 메시지 카탈로그를 사용합니다. 그 밖의 언어 태그는 도구 메시지를 영어로 대체한 사실을 표시하고 AI가 요청 언어로 설명할 수 있습니다. CLI 옵션·JSON 키·기술 오류는 영어를 유지합니다.

`--lang ko`처럼 명령 앞에 언어를 지정합니다. 원문·ID·분류·권한은 바꾸지 않습니다. 서로 다른 언어로 검색할 때는 원래 질문을 보존하고 `--search-query`에 원천 언어 검색어를 따로 전달할 수 있습니다. 새 CJK 토큰화용 색인 형식으로 이전 색인은 재생성이 필요하며, 출력 언어 변경만으로 현재 색인을 다시 만들지는 않습니다. [지원 범위·번역·검색 규칙](skills/evidence-first/references/languages.md).
