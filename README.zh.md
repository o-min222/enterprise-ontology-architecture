> 插件版 0.1.1 preview：[安装与更新 (English)](docs/plugin-guide.md) · [한국어 안내](docs/plugin-guide.ko.md)。[MIT 许可证](LICENSE)。尚未在官方目录上架。

# Enterprise Ontology Architecture：中文快速入门

[한국어](README.md) · [English](README.en.md) · [日本語](README.ja.md) · 中文

> **本项目要解决的问题**
> 各部门对"库存"、"交付"、"风险"的定义不一致，估计值和AI输出覆盖共享事实，仅靠工具引入无法自动保证语义一致性或来源追溯。本项目提出**将原始记录和共享语义作为共享资产管理，同时独立保留各方解读**的设计原则和AI工作方式。

---

## 两个层次

```
┌─────────────────────────────────────────────────────────────┐
│  Layer A: 企业本体参考架构与治理                              │
│  · 三层结构 + 独立解读存储                                   │
│  · 四大设计原则（共享、独立、比例、可追溯）                    │
│  · 5×4 独立分类系统                                         │
│  · 平台中立：可应用于Palantir、现有RDBMS、图数据库             │
└─────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────┐
│  Layer B: Evidence-First AI技能与插件                       │
│  · 将Layer A原则应用于AI工作流                               │
│  · 仅从行为准则开始，按需添加Wiki/SQLite/图数据库/RAG          │
│  · Codex · Claude Code 插件 / 通用技能文件夹                 │
└─────────────────────────────────────────────────────────────┘
```

**Layer A**（企业本体架构）不依赖AI独立存在。**Layer B**（Evidence-First技能）将AI视为外部使用者，遵循Layer A原则。

详细的三层结构（L1原始记录、L2共享语义模型、独立解读存储、L3应用）、四大设计原则、5×4独立分类系统、治理、元数据和安全的完整说明请参阅 [한국어](README.md) 或 [English](README.en.md) 完整版README。

---

## 核心原则

| 原则 | 含义 |
|------|------|
| **共享** | L1原始数据和L2模型在授权范围内可重新访问。L2共享定义存储在`concept_definition`表中 |
| **独立** | 评估和推测不会随意覆盖共享事实 |
| **比例** | 根据重要性和风险调整管理级别 |
| **可追溯** | 来源、收集背景、定义和变更历史可验证 |

> L2定义变更前3步检查：(1) 识别影响对象，(2) 确认逻辑冲突，(3) 将依赖决定加入重新审核队列。详情参见完整版README。

> AI是本体的外部使用者，不是必要组成部分。

---

## Evidence-First 技能安装

1. 按照[英文安装指南](docs/evidence-first-installation.en.md)复制整个 skills/evidence-first 文件夹。
2. 告诉AI："使用 Evidence-First，并用中文回答。"标准 [SKILL.md](skills/evidence-first/SKILL.md) 使用英文，但不要求AI只能用英文回答。
3. 分别选择存储方式（无、Wiki、SQLite、图数据库或组合）和功能（基本查询、关系查询、RAG），之后可按需添加或迁移。
4. AI可在已有授权范围内提出、执行并验证必要改进；现有方式足够时保持简单。

```sh
python "PATH_TO_SKILL/scripts/workspace.py" --root "PROJECT" --lang zh init --mode wiki
python "PATH_TO_SKILL/scripts/workspace.py" --root "PROJECT" enable rag
python "PATH_TO_SKILL/scripts/rag.py" --root "PROJECT" build
python "PATH_TO_SKILL/scripts/rag.py" --root "PROJECT" --lang zh retrieve --question "冷却原因是否已确认？" --search-query "cooling cause"
```

将 PATH_TO_SKILL 和 PROJECT 替换为实际路径。最后一条命令示范如何为英文资料使用来源语言关键词。RAG只索引已登记的记录，实际使用前需在权限范围内准备资料。

---

## 5×4 独立分类系统

`information_type` 5种与 `verification_status` 4种是独立的两个轴。

| information_type | 含义 |
|------------------|------|
| `observation` | 观测或记录的事件 |
| `hypothesis` | 假设或估计 |
| `reviewed_assessment` | 依据标准审查的评估 |
| `official_decision` | 组织采纳的正式判断 |
| `execution_result` | 实际执行尝试及结果 |

| verification_status | 含义 |
|--------------------|------|
| `unverified` | 未确认 |
| `in_review` | 确认中 |
| `verified` | 已确认（记录范围、方法、依据） |
| `disputed` | 存在反驳或冲突的依据 |

20种组合均有效。确认决定的存在并不证明决定内容的正确性，也不授予执行权限。

---

## 文档地图

| 文档 | 内容 |
|------|------|
| [完整版 README（한국어）](README.md) | Layer A/B、三层结构、四原则、5×4分类、治理 |
| [完整版 README（English）](README.en.md) | 英文完整指南 |
| [标准 SKILL.md](skills/evidence-first/SKILL.md) | Evidence-First 技能（英文） |
| [安装指南](docs/evidence-first-installation.en.md) | Codex·Claude Code、项目指令集成 |
| [虚构样例](skills/evidence-first/examples/README.en.md) | 冲突、独立评估、执行、设置 |
| [多语言支持](skills/evidence-first/references/languages.md) | 目录、语言回退、搜索 |

Wiki标签和RAG生成规则提供简体中文目录。CLI选项、JSON键和技术错误信息保留英文，AI可用中文解释。

语言选项不会改变原文、ID、information_type、verification_status或权限。翻译说明不等于原始证据或已验证事实。这里没有宣称所有参考文档均已有审阅过的中文译本；AI可参考维护的英文或韩文指南进行说明。
