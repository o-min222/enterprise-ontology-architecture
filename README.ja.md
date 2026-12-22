> プラグイン版 0.1.1 preview: [インストール・更新 (English)](docs/plugin-guide.md) · [한국어 안내](docs/plugin-guide.ko.md)。[MIT ライセンス](LICENSE)。公式ディレクトリには未掲載です。

# Enterprise Ontology Architecture：日本語クイックスタート

[한국어](README.md) · [English](README.en.md) · 日本語 · [中文](README.zh.md)

> **このプロジェクトが解決する問題**
> 部門ごとに「在庫」「納期」「リスク」の定義が異なり、推定やAI出力が共有された事実を上書きし、ツール導入だけでは意味の一貫性や出典が自動的に保証されません。このプロジェクトは、**原典記録と共有意味論を共有資産として管理しつつ、解釈は独立して保持する**設計原則とAI作業方式を提案します。

---

## 2つのレイヤー

```
┌─────────────────────────────────────────────────────────────┐
│  Layer A: 企業オントロジー参照アーキテクチャ＆ガバナンス       │
│  · 3層構造 ＋ 独立解釈ストア                                 │
│  · 4つの設計原則（共有・独立・比例・追跡可能性）               │
│  · 5×4 独立分類システム                                     │
│  · プラットフォーム中立：Palantir、既存RDBMS、Graph DBに適用可能│
└─────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────┐
│  Layer B: Evidence-First AIスキル＆プラグイン                │
│  · Layer A原則をAIワークフローに適用                         │
│  · 行動指針のみで開始、必要に応じてWiki/SQLite/Graph DB/RAG追加│
│  · Codex・Claude Code プラグイン / 汎用スキルフォルダ         │
└─────────────────────────────────────────────────────────────┘
```

**Layer A**（企業オントロジーアーキテクチャ）はAIなしでも独立して成立します。**Layer B**（Evidence-Firstスキル）はAIを外部利用者として扱い、Layer A原則に従います。

詳細な3層構造（L1原典記録・L2共有意味モデル・独立解釈ストア・L3活用）、4つの設計原則、5×4独立分類システム、ガバナンス、メタデータ・セキュリティの詳細は [한국어](README.md) または [English](README.en.md) の完全版READMEをご参照ください。

---

## 核心原則

| 原則 | 意味 |
|------|------|
| **共有** | L1原典とL2モデルは権限範囲内で再アクセス可能。L2共有定義は`concept_definition`テーブルに格納 |
| **独立** | 評価・推定が共通事実を任意に上書きしない |
| **比例** | 重要度とリスクに応じて管理レベルを調整 |
| **追跡可能性** | 出典、収集文脈、定義、変更履歴を確認可能 |

> L2定義変更前の3段階チェック：(1) 影響対象の特定、(2) 論理的矛盾の確認、(3) 依存決定の再検討キュー登録。詳細は完全版READMEを参照。

> AIはオントロジーの外部利用者であり、必須要素ではありません。

---

## Evidence-First スキルのインストール

1. [インストール手順（英語）](docs/evidence-first-installation.en.md)に従い、skills/evidence-first フォルダー全体をコピーします。
2. 「Evidence-First を使い、日本語で回答してください」とAIに依頼します。標準の [SKILL.md](skills/evidence-first/SKILL.md) は英語ですが、回答言語を英語に限定しません。
3. 保存方法（なし・Wiki・SQLite・グラフDB・組合せ）と機能（基本検索・関係探索・RAG）を別々に選びます。必要になった時点で追加・移行できます。
4. 既存の権限内で必要な改善を提案・実行・検証し、十分に機能する方法は維持します。

```sh
python "PATH_TO_SKILL/scripts/workspace.py" --root "PROJECT" --lang ja init --mode wiki
python "PATH_TO_SKILL/scripts/workspace.py" --root "PROJECT" enable rag
python "PATH_TO_SKILL/scripts/rag.py" --root "PROJECT" build
python "PATH_TO_SKILL/scripts/rag.py" --root "PROJECT" --lang ja retrieve --question "冷却原因は確認されましたか？" --search-query "cooling cause"
```

PATH_TO_SKILL と PROJECT は実際のパスに置き換えます。最後の検索例は英語の資料に対する検索語の例です。RAGは登録された記録を検索するため、実際の利用では許可された資料を登録してください。

---

## 5×4 独立分類システム

`information_type` 5種と `verification_status` 4種は独立した軸です。

| information_type | 意味 |
|------------------|------|
| `observation` | 観測・記録されたイベント |
| `hypothesis` | 仮説・推定 |
| `reviewed_assessment` | 基準に照らして検討された評価 |
| `official_decision` | 組織が採択した公式判断 |
| `execution_result` | 実際の実行試行と結果 |

| verification_status | 意味 |
|--------------------|------|
| `unverified` | 未確認 |
| `in_review` | 確認中 |
| `verified` | 確認済み（範囲・方法・根拠を記録） |
| `disputed` | 反論または矛盾する根拠あり |

20個の組み合わせすべてが有効です。決定の存在を確認することは、決定内容の妥当性を証明することでも、実行権限を付与することでもありません。

---

## ドキュメントマップ

| ドキュメント | 内容 |
|-------------|------|
| [完全版 README（한국어）](README.md) | Layer A/B、3層構造、4原則、5×4分類、ガバナンス |
| [完全版 README（English）](README.en.md) | 英語版完全ガイド |
| [標準 SKILL.md](skills/evidence-first/SKILL.md) | Evidence-First スキル（英語） |
| [インストール手順](docs/evidence-first-installation.en.md) | Codex・Claude Code、プロジェクト指示連携 |
| [架空サンプル](skills/evidence-first/examples/README.en.md) | 競合・独立評価・実行・設定 |
| [言語サポート](skills/evidence-first/references/languages.md) | カタログ、言語フォールバック、検索 |

Wikiの見出し・RAG生成規則には日本語カタログがあります。CLIのオプション・JSONキー・技術的エラーは英語を維持します。AIはそれらを日本語で説明できます。

原文・ID・information_type・verification_status・権限は翻訳で変更しません。翻訳説明を原典や検証済み事実と混同しないでください。日本語の全参照文書が校閲済みという意味ではありません。英語・韓国語の維持された手順を参照して説明できます。
