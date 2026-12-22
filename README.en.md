# Enterprise Ontology Architecture

![Evidence-First — sources, meaning, independent reasoning](assets/banner.svg)

[한국어](README.md) · English · [日本語](README.ja.md) · [中文](README.zh.md)

> **The problem this repository addresses**
> Departments define "inventory", "delivery", and "risk" differently. Estimates and AI outputs overwrite shared facts. Tool adoption does not automatically guarantee semantic consistency or provenance. This project proposes design principles and AI practices that **manage source records and shared semantics as shared assets while preserving interpretations independently**.

---

## Two Layers

```
┌─────────────────────────────────────────────────────────────────────────────┐
│  Layer A: Enterprise Ontology Reference Architecture & Governance           │
│  ─────────────────────────────────────────────────────────────              │
│  · 3-Layer Structure + Independent Interpretation Store                     │
│  · 4 Design Principles (Sharing, Independence, Proportionality, Traceability)│
│  · 5×4 Independent Classification System                                    │
│  · Governance, Metadata, Security, and Incremental Implementation           │
│  · Platform-neutral: applicable to Palantir, existing RDBMS, Graph DB       │
└─────────────────────────────────────────────────────────────────────────────┘
                                      ↓
┌─────────────────────────────────────────────────────────────────────────────┐
│  Layer B: Evidence-First AI Skill & Plugin                                  │
│  ─────────────────────────────────────────────────────────────              │
│  · Applies Layer A principles to AI workflows                               │
│  · Start with behavioral guidance; add Wiki/SQLite/Graph DB/RAG when needed │
│  · Codex & Claude Code plugins / universal skill folder                     │
└─────────────────────────────────────────────────────────────────────────────┘
```

**Layer A** (Enterprise Ontology Architecture) exists independently of AI. **Layer B** (Evidence-First Skill) treats AI as an external consumer and follows Layer A principles.

---

## Layer A: Enterprise Ontology Reference Architecture

### 3-Layer Structure + Independent Interpretation Store

```
        ┌─────────────────────────────────────────────────────────┐
        │                    L3  Consumption Layer                │
        │       Business Apps · BI · APIs · AI Agents             │
        │              (External Consumers)                       │
        └─────────────────────────────────────────────────────────┘
                           ↕                 ↕
   ┌───────────────────────────────┐  ┌────────────────────────────┐
   │      L2  Shared Semantic      │  │   Independent Interpretation│
   │           Model               │  │         Store               │
   │  Objects · Properties ·       │  │  Personal/Dept/AI           │
   │  Relationships · Definitions  │  │  assessments & estimates    │
   │  Constraints · Versions       │  │  Author/purpose preserved   │
   └───────────────────────────────┘  └────────────────────────────┘
                           ↕
        ┌─────────────────────────────────────────────────────────┐
        │                    L1  Shared Source Records            │
        │            DB · Documents · Logs · Sensors · Events     │
        │         Collection purpose/scope/period/method recorded │
        └─────────────────────────────────────────────────────────┘
```

| Layer | Role | Example |
|-------|------|---------|
| **L1 Source Records** | Selective representation of events/state; not absolute truth; collection context preserved | Sensor log: "09:00 stopped, 09:40 resumed" |
| **L2 Shared Model** | Enterprise-agreed objects, definitions, relationships; all consumers use the same semantics. Terms, formulas, and SQL expressions stored in `concept_definition` table | `recorded_downtime_minutes` definition |
| **Independent Interpretation** | Each party evaluates the same L1/L2 by their own criteria; kept separate from shared facts | Production: "delivery risk ↑", Maintenance: "recurrence judgment pending" |
| **L3 Consumption** | Apps/BI/AI query and use L1/L2/interpretations; AI is not a required component of the ontology | Dashboards, alerts, agent queries |

#### 40-Minute Equipment Outage Example

| Role | Observation/Assessment | Storage Location |
|------|----------------------|------------------|
| **L1 Sensor** | 09:00–09:40 downtime recorded (40 min) | Shared source records |
| **Wiki Summary** | "20 min downtime, cooling cause" (no source/correction evidence) | Conflict requires comparison |
| **Production Team** | 40 min → same-day shipping risk ↑ | Independent interpretation (criterion: delivery commitment) |
| **Maintenance Team** | Cannot conclude recurrence risk from single incident | Independent interpretation (criterion: 30-day history, inaccessible) |
| **Finance Team** | Estimated loss $500 | Independent interpretation (criterion: hourly unit cost) |

The three assessments have different authors, purposes, and criteria—they are not averaged into a single "official risk" that overwrites L2.

> See the complete PostgreSQL implementation in [examples/manufacturing-postgres/](examples/manufacturing-postgres/README.en.md).

---

### 4 Design Principles

| Principle | Meaning | Why It Matters |
|-----------|---------|----------------|
| **1. Sharing** | L1 sources and L2 models are re-accessible within authorization scope | Single source instead of departmental silos |
| **2. Independence** | Assessments/estimates do not arbitrarily overwrite shared facts | AI outputs don't contaminate sources |
| **3. Proportionality** | Management level adjusts by reuse frequency, decision impact, regulatory risk | Strict on core items without excessive bureaucracy |
| **4. Traceability** | Provenance, collection context, definitions, and correction history remain verifiable | Independent verification rather than neutrality declaration |

> When recording reality, we choose what to observe and omit. When building models, we decide which objects and relationships matter. Therefore, the goal is not to declare the absence of bias but to **record the context of choices so that others can independently verify and reinterpret**.

---

### 5×4 Independent Classification System

The 5 `information_type` values and 4 `verification_status` values are **two independent axes**.

| information_type | Meaning | All verification statuses allowed |
|------------------|---------|----------------------------------|
| `observation` | An observed/recorded event | Sensor record exists but actual time may be disputed |
| `hypothesis` | A hypothesis or estimate | Bounded review does not promote to universal fact |
| `reviewed_assessment` | An assessment reviewed against criteria | Review completion ≠ assessment validity |
| `official_decision` | A formally adopted organizational judgment | Adoption authority/time ≠ decision content validity |
| `execution_result` | An actual execution attempt and result | API response recorded but actual completion may be unconfirmed |

| verification_status | Meaning |
|--------------------|---------|
| `unverified` | Stated scope not yet confirmed |
| `in_review` | Confirmation in progress (in progress = conclusion not finalized) |
| `verified` | Confirmed by scope/method/evidence (no generalization beyond valid conditions) |
| `disputed` | Contradicting or conflicting evidence exists (not final falsification) |

**All 20 combinations allowed**: `reviewed_assessment/unverified`, `official_decision/disputed`, `execution_result/in_review`, etc.

> "The committee decided to restart" (`official_decision/verified`) and "the equipment is safe" are separate claims. Verifying decision existence ≠ proving decision content validity ≠ current execution authority.

---

### Governance and Decision Convergence

#### 5 Change Paths

| Request Type | Responsibility | Processing |
|--------------|---------------|------------|
| **L1 Source Fact Correction** | Source system owner | Evidence comparison, preserve prior value/correction reason |
| **L2 Shared Definition Change** | Model owner, affected departments | 3-step logical impact check, version release, rollback plan |
| **Interpretation/Assessment Sharing** | Author, business owner | Preserve as shared "assessment", no automatic promotion to fact |
| **Official Judgment Adoption** | Business authority | Record criteria, validity period, withdrawal conditions |
| **Actual Business Execution** | Authorized party or approval rule | Audit log, cancellation/compensation measures |

**3-Step Pre-Change Check for L2 Definitions**: (1) Identify affected items—find existing assertions/decisions whose classification or calculation changes under the revised definition, (2) Check logical conflicts—verify no contradictions between new and existing rules, (3) Queue re-review—enqueue dependent decisions into `re_review_queue`. Example: Expanding "library access = enrolled students" to include graduates may conflict with a rule "library users = eligible for student discount."

> See detailed procedures in the [Decision Convergence Playbook](docs/decision-convergence-playbook.en.md).

#### 3-Tier Proportionate Management

| Tier | Target | Required Elements |
|------|--------|-------------------|
| **Core** | Financial, regulatory, PII, enterprise-critical | Provenance, definitions, approvals, audit, periodic review |
| **Standard** | Repeatedly reused data | Automated metadata, periodic checks |
| **Lightweight** | Low-impact one-off material | Minimum ID, source, timestamp |

#### 4 Trust/Cost Metrics

| Metric | Calculation |
|--------|-------------|
| Evidence Traceability Rate | Checked items with valid source links / total checked items |
| Semantic Conflict Rate | Discovered definition conflicts / reviewed definitions |
| Fact/Assessment Confusion Count | Cases where interpretation was incorrectly recorded as source fact |
| Monthly Maintenance Hours / TCO | Operational cost tracking |

---

### Automated Metadata and Lineage

| Collection Point | Automatic Recording (CDC/ETL/dbt/OpenLineage) | Human Accountability Checkpoint |
|-----------------|----------------------------------------------|--------------------------------|
| L1 Ingestion | Source system, object ID, collection time, version | Collection purpose, scope, period, missingness |
| L2 Computation | Input IDs, definition version, computation time | Impact analysis on definition changes |
| AI/Script Output | Default `hypothesis` + `unverified` tagging | Evidence/authority for `verified`/`official_decision` transition |
| Interpretation Authoring | Author, model, timestamp | Purpose, criteria, sharing scope |

> The system automatically collects most metadata; humans are responsible only for high-impact checkpoints like `verified`, `disputed`, and `official_decision`. See [Automated Metadata Capture](docs/automated-metadata-lineage.en.md) for detailed patterns.

---

### Security/ACL and 4-Step Action Contract

#### Access Control Example (PostgreSQL RLS-based)

```
┌──────────────────────────────────────────────────────────┐
│  Row-Level Security (RLS)                                │
│  · Restrict L1/L2/interpretation access by user role     │
│  · PII and sensitive column masking                      │
│  · Role-based views expose only required scope           │
└──────────────────────────────────────────────────────────┘
```

#### 4-Step Execution Flow

| Step | Description |
|------|-------------|
| **1. Dry-run** | Pre-calculate target, changes, impact scope; no actual changes |
| **2. Auth/Policy** | Verify account, role, approval rules, organizational policy |
| **3. Idempotency-key Execution** | Execute once with duplicate-prevention key; query state on timeout |
| **4. Audit & Compensation** | Record audit log; cancellation/compensation on failure |

> `verified` indicates confirmation scope, not execution permission. An official decision does not by itself grant AI account write authority. See [Security/ACL and Action Contract](docs/security-acl-action-contract.en.md) for detailed policy.

---

### Start Small: Incremental Implementation

#### Manufacturing 4-Object Example

| Object | Role |
|--------|------|
| **Product** | Item master, L2 definitions |
| **Warehouse** | Location, storage conditions |
| **Order** | Sales/purchase events |
| **Inventory Event** | Receipt/shipment/movement/adjustment logs (L1) |

**Starting Steps:**
1. Preserve ERP/warehouse system originals, link identifiers
2. Agree on "available inventory", "shipment complete" meaning/formulas (L2)
3. Keep sales stockout risk / logistics delivery outlook as separate interpretations
4. Use the same shared objects in existing reports and procurement reviews
5. Measure traceability rate, rework, error costs → decide on expansion

> **Reference Implementation:** See [PostgreSQL Manufacturing Reference](examples/manufacturing-postgres/README.en.md) for the 40-minute outage scenario DDL, synthetic data, verification queries, and the `concept_definition` table (available inventory, shipment complete definitions).

#### Technology is a tool, not the ontology itself

| Technology | Role | Is it the ontology? |
|------------|------|---------------------|
| **RDBMS** | Structured objects, state, referential integrity | ✗ Implementation foundation |
| **Graph DB** | Complex relationship traversal | ✗ Optional storage technology |
| **Wiki** | Original documents, personal interpretations | ✗ Storage/editing medium |
| **RAG** | Evidence retrieval for AI | ✗ Usage pattern |
| **API/MCP** | Authorized query, business execution | ✗ Interface |

> **Searchable ≠ Reliable.** Deploying a Wiki or RAG does not automatically guarantee semantic consistency or provenance.

---

### Palantir Positioning and Claim Boundaries

| Aspect | Palantir Foundry | This Project |
|--------|-----------------|--------------|
| Focus | Integrated enterprise data and operations platform | Platform-neutral design and governance principles |
| Implementation | Integrated platform | Incremental start from existing RDBMS/APIs |
| Interpretation Management | Separable by design | Separate by default |

> These principles are applicable to organizations using Palantir. The difference is not feature availability but what is adopted as the default operating principle.

#### Claim Boundaries

| Supported Concerns | Claims Requiring Further Evidence |
|-------------------|----------------------------------|
| Definition conflicts in collaborative ontologies | Generalization that most enterprise ontologies are contaminated |
| Difficulty in provenance management | Claim that interpretation separation is optimal for all organizations |
| Change governance | Guarantees of specific ROI figures |
| Model error possibility | Reading vendor "savings opportunities" as net realized savings |

> This is a public repository. No internal enterprise documents, personal information, or confidential data are published.

---

## Layer B: Evidence-First AI Skill

**Check evidence, separate interpretation, and act within authority.**

Applies Layer A principles to AI workflows. Start with behavioral guidance; add Wiki/SQLite/Graph DB/RAG when useful.

### Quick Install

**Codex CLI:**
```sh
codex plugin marketplace add o-min222/enterprise-ontology-architecture
codex plugin add evidence-first@evidence-first-plugins
```

**Claude Code:**
```text
/plugin marketplace add o-min222/enterprise-ontology-architecture
/plugin install evidence-first@evidence-first-plugins
```

After installation: "Set up Evidence-First. Use English and start with behavior only."

| Need | Provided |
|------|----------|
| Evidence-led analysis and coding | Core guidance, 5×4 independent classification, proportionate verification |
| Durable project knowledge | Optional Wiki, SQLite, real Oxigraph Graph DB |
| Cited retrieval | Local BM25 RAG; AI generates grounded answers |
| Better working methods | Observed friction, concrete proposal, authorized execution, outcome review |
| Language choice | English/Korean full guides; Japanese/Chinese quickstarts; multilingual responses |

> Plugin instructions do not expand the AI host's actual permissions. Installation does not automatically deploy AGENTS.md or CLAUDE.md to target projects.

---

## Document Map

### Architecture & Governance (Layer A)

| Document | Content |
|----------|---------|
| [Design Principles](docs/architecture-principles.md) | 4 principles, 3-layer structure, 5×4 classification (Korean) |
| [Ontology Concepts](docs/ontology-concepts.md) | L1/L2/L3 definitions, traceability vs neutrality (Korean) |
| [Data Governance](docs/data-governance.md) | 5 change paths, 3-tier management, 4 metrics (Korean) |
| [Decision Convergence Playbook](docs/decision-convergence-playbook.en.md) | Interpretation to official decision procedures |
| [Automated Metadata Capture](docs/automated-metadata-lineage.en.md) | CDC/ETL/AI default patterns |
| [Security/ACL and Action Contract](docs/security-acl-action-contract.en.md) | RLS policy, 4-step execution contract |
| [Implementation Guide](docs/implementation-guide.md) | 4-object start, technology roles, expansion decisions (Korean) |
| [Palantir Comparison](docs/palantir-comparison.md) | Platform-neutral principles vs Foundry (Korean) |
| [References and Boundaries](docs/references.md) | Supported concerns vs claims needing evidence (Korean) |
| [Architecture Overview (EN)](docs/architecture.en.md) | English architecture summary |

### Reference Implementation

| Document | Content |
|----------|---------|
| [PostgreSQL Manufacturing Reference](examples/manufacturing-postgres/README.en.md) | 40-minute outage scenario |
| [Schema DDL](examples/manufacturing-postgres/001_schema.sql) | Tables, constraints, RLS definitions |
| [Synthetic Data](examples/manufacturing-postgres/002_seed_data.sql) | Test seed data |
| [Verification Queries](examples/manufacturing-postgres/003_verification_queries.sql) | Architecture principle verification |

### Evidence-First Skill (Layer B)

| Document | Content |
|----------|---------|
| [Standard SKILL.md](skills/evidence-first/SKILL.md) | Standard entry point (English) |
| [Korean Skill](skills/evidence-first/SKILL.ko.md) | Korean version |
| [Installation Guide](docs/evidence-first-installation.en.md) | Codex/Claude Code, project instruction integration |
| [Plugin Guide](docs/plugin-guide.md) | Activation, updates, removal, compatibility |

### Skill Reference Documents

| Document | Content |
|----------|---------|
| [Information Model](skills/evidence-first/references/information-model.en.md) | 5×4 independent classification, JSON Schema |
| [Provenance Policy](skills/evidence-first/references/provenance-policy.en.md) | Conflicts, missingness, corrections, public scope |
| [Action Policy](skills/evidence-first/references/action-policy.en.md) | Judgment vs execution authority, 4-step flow |
| [Workspace Lifecycle](skills/evidence-first/references/workspace-lifecycle.en.md) | Initial selection, additions, migration, primary switching |
| [Graph/RAG Guidance](skills/evidence-first/references/graph-and-rag.en.md) | Oxigraph RDF, local BM25 search |
| [Adaptive Environment](skills/evidence-first/references/adaptive-environment.en.md) | Observe → propose → execute → verify |
| [Efficient Work](skills/evidence-first/references/efficient-work.en.md) | Minimize burden while preserving quality |
| [Multilingual Support](skills/evidence-first/references/languages.md) | Catalogs, language fallback, cross-language search |

### Examples & Tests

| Document | Content |
|----------|---------|
| [Synthetic Examples](skills/evidence-first/examples/README.en.md) | Conflicts, independent assessments, execution, setup, efficiency |
| [Synthetic Sources](skills/evidence-first/examples/synthetic-sources.en.md) | L1/L2/interpretation sample data |
| [Behavior Scenarios](tests/scenarios.en.md) | Test cases |
| [Validation Report](tests/validation-report.en.md) | 55 automated tests, independent evaluation results |
| [Test Execution](tests/README.en.md) | `python -m unittest discover -s tests -v` |

### Implementation Prompts

| Document | Content |
|----------|---------|
| [Prompt Guide](prompts/README.en.md) | Starting points for AI input |
| [Local Wiki Setup](prompts/local-llm-wiki.en.md) | Markdown Wiki prompt |
| [PostgreSQL Model](prompts/postgresql-setup.en.md) | Shared model design prompt |
| [Validation Check](prompts/validation.en.md) | Recovery and integrity prompt |

---

## License & Contributing

Distributed under the [MIT License](LICENSE). Preserve copyright and permission notice when using, modifying, or redistributing.

[Contributing](CONTRIBUTING.md) · [Support Status](SUPPORT.md) · [Privacy](PRIVACY.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md)
