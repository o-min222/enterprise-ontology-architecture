# 참고자료와 주장 범위

## 개념과 표준
- Gruber, T. R. (1993). *A Translation Approach to Portable Ontology Specifications*. Knowledge Acquisition 5(2), 199–220.
- [W3C OWL Guide](https://www.w3.org/TR/owl-guide/)
- [W3C PROV-O](https://www.w3.org/TR/prov-o/)
- [Palantir Foundry Ontology](https://www.palantir.com/docs/foundry/ontology)

## 협업·관점·출처
- [How Ontologies are Made: Studying the Hidden Social Dynamics Behind Collaborative Ontology Engineering Projects](https://pmc.ncbi.nlm.nih.gov/articles/PMC3845806/)

## 구현 도구 참고 사례

아래는 온톨로지 관련 오픈소스 프로젝트 참고 사례이다. 이들은 아키텍처/거버넌스 원칙을 대체하지 않으며, 프로덕션 도입 전 보안 검토가 필요하다.

| 프로젝트 | 설명 |
|----------|------|
| [NVIDIA Auto Ontology](https://github.com/NVIDIA/auto-ontology) | LLM 기반 자동 온톨로지 추출 및 정확도 평가 도구 |
| [Ontology Anything](https://github.com/gogoymh/ontology-anything) | 범용 온톨로지 생성 및 관리 프레임워크 |
| [Microsoft Ontology Playground](https://github.com/microsoft/Ontology-Playground) | 온톨로지 실험 및 프로토타이핑 환경 |
| [HelixDB Foundry](https://github.com/HelixDB/helix-foundry) | 그래프 기반 데이터 파운드리 (엄격 ACL 전파 참조) |
| [Databricks Unity Ontology](https://github.com/unitycatalog/unitycatalog/tree/ontology) | Unity Catalog 기반 온톨로지 확장 (정의 공개/링크 마스킹 참조) |
| [Open Ontologies](https://github.com/fabio-rovai/open-ontologies) | 공개 도메인 온톨로지 모음 |

**주의**: 위 도구들은 참고 사례로 제공되며, 특정 도구를 필수 스택으로 권장하지 않는다. 각 조직의 요구사항, 보안 정책, 기존 인프라에 맞게 평가 후 선택해야 한다.

## 주장의 경계
**근거가 있는 문제:** 협업 온톨로지의 정의 충돌, 출처 관리, 변경 거버넌스, 의미 모델의 오류 가능성.

**추가 실증이 필요한 주장:** 대부분의 기업 온톨로지가 이미 오염되었다는 일반화, 해석 분리 구조가 모든 조직에서 최적이라는 주장, 특정 ROI 수치.

공급업체가 공개한 '절감 기회'는 확정된 순절감액과 구분해야 한다. 시맨틱 레이어 조사 수치를 온톨로지 자체의 도입률로 읽어서도 안 된다.
